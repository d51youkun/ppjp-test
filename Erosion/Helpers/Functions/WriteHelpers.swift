//
//  WriteHelpers.swift
//  Erosion
//
//  Hardened in-place storage write protocol (Zero 0-byte window + F_FULLFSYNC + automatic rollback).
//

import Foundation
import Darwin

private nonisolated func fullFsyncSafe(_ fd: Int32) -> Bool {
    if fcntl(fd, F_FULLFSYNC) == 0 {
        return true
    }
    return fsync(fd) == 0
}

func writeFileTemp(_ data: Data, to url: URL) -> (Bool, String) {
    if url.lastPathComponent == "com.apple.MobileGestalt.plist"
        && url.path.contains("mobilegestaltcache") {
        return (false, "対策版ガード: MobileGestalt への直接書き込みは禁止されています（事故対策）")
    }
    guard !data.isEmpty else {
        return (false, L("拒绝写入 0 字节空数据！"))
    }
    do {
        var statBuf = stat()
        let hasOriginal = (stat(url.path, &statBuf) == 0)

        let tempURL = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString).tmp")
        try data.write(to: tempURL, options: [.withoutOverwriting])
        defer { try? fm.removeItem(at: tempURL) }

        if hasOriginal {
            _ = chmod(tempURL.path, statBuf.st_mode & 0o7777)
            _ = chown(tempURL.path, statBuf.st_uid, statBuf.st_gid)
            let _ = try fm.replaceItemAt(url, withItemAt: tempURL)
            _ = chmod(url.path, statBuf.st_mode & 0o7777)
            _ = chown(url.path, statBuf.st_uid, statBuf.st_gid)
        } else {
            try fm.moveItem(at: tempURL, to: url)
        }

        return (true, "succeeded")
    } catch {
        print("(fm) failed to write file: \(error.localizedDescription)")
        return (false, error.localizedDescription)
    }
}

/// Safe in-place write preserving Inode, ownership, permissions, and xattrs.
/// Overwrites directly via `pwrite` WITHOUT pre-truncating to 0 bytes, truncates tail only after write,
/// flushes physical NAND via `F_FULLFSYNC`, verifies full readback, and rolls back `og` on any failure.
/// 対策版 2.2.6: MobileGestalt 本体への書き込みは mgWriteDetailed
/// （中央ガード＋読回検証＋ロールバック）経由のみ許可する。
/// 任意ファイル置換・ファイルブラウザ等からの直接書き込みは遮断する。
nonisolated(unsafe) var mgGuardedWriteInProgress = false

nonisolated func writeFileAtomically(_ data: Data, to url: URL, allowEmpty: Bool = false, createIfMissing: Bool = false) -> (Bool, String) {
    if url.lastPathComponent == "com.apple.MobileGestalt.plist"
        && url.path.contains("mobilegestaltcache")
        && !mgGuardedWriteInProgress {
        return (false, "対策版ガード: MobileGestalt への直接書き込みは禁止されています（事故対策）。MobileGestalt 編集画面から差分確認つきで適用してください")
    }
    if !allowEmpty && data.isEmpty {
        return (false, L("安全拦截：禁止向目标文件原位写入 0 字节空数据！"))
    }

    // 対象がまだ存在しない画面（初回の statusBarOverrides 等）向けの新規作成経路。
    // 存在しないこと（ENOENT）と、存在するが読めないこと（権限等）を区別する。
    var statBuf = stat()
    if stat(url.path, &statBuf) != 0 {
        let statErrno = errno
        if statErrno == ENOENT {
            if createIfMissing {
                return createFileAtomically(data, to: url)
            }
            return (false, Bi(
                "【阶段：目标文件到达】目标文件不存在（errno=\(statErrno)）：\(url.path)",
                "[Stage: target reach] Target file does not exist (errno=\(statErrno)): \(url.path)",
                "【段階：対象ファイル到達】対象ファイルが存在しません（errno=\(statErrno)）：\(url.path)"
            ))
        }
        return (false, Bi(
            "【阶段：目标文件到达】无法确认目标文件状态（errno=\(statErrno)）：\(url.path)",
            "[Stage: target reach] Cannot stat target file (errno=\(statErrno)): \(url.path)",
            "【段階：対象ファイル到達】対象ファイルの状態を確認できません（errno=\(statErrno)）：\(url.path)"
        ))
    }

    let og: Data
    do {
        og = try Data(contentsOf: url)
    } catch {
        let nsError = error as NSError
        return (false, Bi(
            "【阶段：备份创建】无法读取原文件，已中止原位写入（\(nsError.domain) \(nsError.code)）：\(url.path)",
            "[Stage: backup] Cannot read original file; in-place write aborted (\(nsError.domain) \(nsError.code)): \(url.path)",
            "【段階：バックアップ作成】元のファイルを読めないため、インプレース書き込みを中止しました（\(nsError.domain) \(nsError.code)）：\(url.path)"
        ))
    }

    let fd = url.path.withCString {
        open($0, O_RDWR | O_CLOEXEC | O_NOFOLLOW)
    }
    guard fd >= 0 else {
        return (false, fileWriteErr.open(errno: errno).localizedDescription + "：\(url.path)")
    }
    defer {
        close(fd)
    }

    do {
        // 1. Overwrite directly from offset 0 via pwrite (NEVER ftruncate to 0 first!)
        try pwriteAll(fd, data, startOffset: 0)

        // 2. Only shrink tail if new payload is shorter than original payload
        if data.count < og.count {
            guard ftruncate(fd, off_t(data.count)) == 0 else {
                throw fileWriteErr.truncate(errno: errno)
            }
        }

        // 3. Flush APFS + NVMe controller cache to physical NAND
        guard fullFsyncSafe(fd) else {
            throw fileWriteErr.sync(errno: errno)
        }

        // 4. Full descriptor readback byte-for-byte verification
        guard lseek(fd, 0, SEEK_SET) == 0 else {
            throw fileWriteErr.verificationFailed
        }
        let verify = try readAll(fd)
        guard verify == data else {
            throw fileWriteErr.verificationFailed
        }
    } catch {
        print("[!] (io) writeFileAtomically failed (\(error)), rolling back \(og.count) original bytes in-place...")
        if (try? pwriteAll(fd, og, startOffset: 0)) != nil {
            _ = ftruncate(fd, off_t(og.count))
            _ = fullFsyncSafe(fd)
        }
        return (false, Bi(
            "原位写入失败，已执行原位回滚：\(error.localizedDescription)：\(url.path)",
            "In-place write failed; rolled back: \(error.localizedDescription): \(url.path)",
            "インプレース書き込みに失敗したため、元の内容へ自動ロールバックしました：\(error.localizedDescription)：\(url.path)"
        ))
    }
    return (true, "succeeded")
}

/// 対象ファイルがまだ無い場合の新規作成。O_EXCL で作り、書き込み＋物理フラッシュ＋
/// 読回検証まで行う。失敗したら作ったファイルを消して「存在しなかった」状態へ戻す
/// （＝新規作成における自動ロールバック）。
private nonisolated func createFileAtomically(_ data: Data, to url: URL) -> (Bool, String) {
    let fd = url.path.withCString {
        open($0, O_RDWR | O_CREAT | O_EXCL | O_CLOEXEC | O_NOFOLLOW, mode_t(0o644))
    }
    guard fd >= 0 else {
        let e = errno
        if e == EEXIST {
            // 競合で先に作られていた場合は通常の原位書き込みへ回す。
            return writeFileAtomically(data, to: url, allowEmpty: data.isEmpty, createIfMissing: false)
        }
        return (false, Bi(
            "【阶段：新建文件】无法创建目标文件（errno=\(e)）：\(url.path)",
            "[Stage: create] Cannot create target file (errno=\(e)): \(url.path)",
            "【段階：新規作成】対象ファイルを作成できません（errno=\(e)）：\(url.path)"
        ))
    }
    do {
        try pwriteAll(fd, data, startOffset: 0)
        guard fullFsyncSafe(fd) else {
            throw fileWriteErr.sync(errno: errno)
        }
        guard lseek(fd, 0, SEEK_SET) == 0 else {
            throw fileWriteErr.verificationFailed
        }
        let verify = try readAll(fd)
        guard verify == data else {
            throw fileWriteErr.verificationFailed
        }
        close(fd)
        return (true, "succeeded")
    } catch {
        close(fd)
        // ロールバック: 作ったファイルを消して元の「存在しない」状態へ戻す。
        _ = unlink(url.path)
        return (false, Bi(
            "【阶段：新建写入】新建文件写入或读回校验失败，已删除新建文件回滚：\(error.localizedDescription)：\(url.path)",
            "[Stage: create-write] Create/write/readback failed; created file removed: \(error.localizedDescription): \(url.path)",
            "【段階：新規作成の書き込み】新規作成したファイルへの書き込み／読回検証に失敗したため、作成したファイルを削除して戻しました：\(error.localizedDescription)：\(url.path)"
        ))
    }
}

private nonisolated enum fileWriteErr: LocalizedError {
    case open(errno: Int32)
    case truncate(errno: Int32)
    case write(errno: Int32)
    case sync(errno: Int32)
    case rollback(errno: Int32)
    case verificationFailed

    var errorDescription: String? {
        switch self {
        case .open(let e):
            return Bi("【阶段：写入打开】打开文件描述符失败 (errno=\(e))",
                      "[Stage: open] Failed to open file descriptor (errno=\(e))",
                      "【段階：書き込み用オープン】ファイルを開けませんでした (errno=\(e))")
        case .truncate(let e):
            return Bi("【阶段：写入】裁剪文件尾部失败 (errno=\(e))",
                      "[Stage: write] Failed to truncate file tail (errno=\(e))",
                      "【段階：書き込み】ファイル末尾の切り詰めに失敗しました (errno=\(e))")
        case .write(let e):
            return Bi("【阶段：写入】写入文件块失败 (errno=\(e))",
                      "[Stage: write] Failed to write file block (errno=\(e))",
                      "【段階：書き込み】ファイルへの書き込みに失敗しました (errno=\(e))")
        case .sync(let e):
            return Bi("【阶段：落盘】物理闪存同步 F_FULLFSYNC 失败 (errno=\(e))",
                      "[Stage: sync] F_FULLFSYNC failed (errno=\(e))",
                      "【段階：物理フラッシュ】F_FULLFSYNC に失敗しました (errno=\(e))")
        case .rollback(let e):
            return Bi("【阶段：回滚】回滚文件失败 (errno=\(e))",
                      "[Stage: rollback] Rollback failed (errno=\(e))",
                      "【段階：ロールバック】元に戻す処理に失敗しました (errno=\(e))")
        case .verificationFailed:
            return Bi("【阶段：读回校验】写后描述符字节比对不一致",
                      "[Stage: readback] Byte-for-byte readback mismatch",
                      "【段階：読回検証】書き込んだ内容と読み戻した内容が一致しません")
        }
    }
}

private nonisolated func readAll(_ fd: Int32) throws -> Data {
    var res = Data()
    var buf = [UInt8](repeating: 0, count: 64 * 1024)

    while true {
        let count = buf.withUnsafeMutableBytes { rawBuffer in
            read(fd, rawBuffer.baseAddress, rawBuffer.count)
        }
        if count > 0 {
            res.append(buf, count: count)
            continue
        }
        if count == 0 {
            return res
        }
        if errno == EINTR {
            continue
        }
        throw fileWriteErr.verificationFailed
    }
}

private nonisolated func pwriteAll(_ fd: Int32, _ data: Data, startOffset: off_t) throws {
    guard !data.isEmpty else { return }

    try data.withUnsafeBytes { rawBuffer in
        guard let base = rawBuffer.baseAddress else {
            throw fileWriteErr.write(errno: EFAULT)
        }

        var written = 0
        while written < data.count {
            let res = pwrite(
                fd,
                base.advanced(by: written),
                data.count - written,
                startOffset + off_t(written)
            )
            if res > 0 {
                written += res
                continue
            }
            if res < 0 && errno == EINTR {
                continue
            }
            throw fileWriteErr.write(errno: errno)
        }
    }
}
