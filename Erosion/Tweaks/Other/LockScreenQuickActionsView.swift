//
//  LockScreenQuickActionsView.swift
//  Erosion / Gestalt+
//
//  ロック画面下部の両端ボタン（iPhoneの懐中電灯／カメラ）を iPad でも置くための設定画面（2.0.1）。
//
//  調査結果:
//  - iPhone の両端ボタンは iOS 18 以降コントロール（Control Center 系）で、
//    ロック画面ごとに PosterBoard 側の設定へ保存される。
//  - iPad では純正の編集画面にこの項目自体が出ず、CoverSheet 側で
//    端末種別により制限されている可能性がある。MobileGestalt に対応キーは見つかっていない。
//  そのため本画面は、実機の PosterBoard ストアと SpringBoard 設定を走査して
//  クイックアクション関連の既存設定構造があればそれを安全機構経由で書き換え、
//  見つからなければ「未発見」と正直に表示してログをコピーできるようにする。
//  存在しない形式を捏造して書き込むことはしない（壁紙ストア破損防止）。
//  iPad 実機でボタンが表示されるかは未確認。
//

import SwiftUI
import UIKit
import CryptoKit

private enum LockQuickControl: String, CaseIterable, Identifiable {
    case none, flashlight, camera, calculator, timer, darkMode, magnifier

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "なし"
        case .flashlight: return "懐中電灯"
        case .camera: return "カメラ"
        case .calculator: return "電卓"
        case .timer: return "タイマー"
        case .darkMode: return "ダークモード"
        case .magnifier: return "拡大鏡"
        }
    }

    var symbol: String {
        switch self {
        case .none: return "slash.circle"
        case .flashlight: return "flashlight.off.fill"
        case .camera: return "camera.fill"
        case .calculator: return "plus.forwardslash.minus"
        case .timer: return "timer"
        case .darkMode: return "moon.fill"
        case .magnifier: return "magnifyingglass"
        }
    }

    /// 既存設定の値がコントロール識別子文字列だった場合の置換候補。
    /// 既存値の形式が識別子らしくない場合は置換しない。
    var identifierCandidates: [String] {
        switch self {
        case .none: return []
        case .flashlight: return ["com.apple.controlcenter.FlashlightModule", "com.apple.flashlight"]
        case .camera: return ["com.apple.controlcenter.CameraModule", "com.apple.camera"]
        case .calculator: return ["com.apple.controlcenter.CalculatorModule", "com.apple.calculator"]
        case .timer: return ["com.apple.controlcenter.TimerModule", "com.apple.timer"]
        case .darkMode: return ["com.apple.controlcenter.DarkModeModule", "com.apple.darkmode"]
        case .magnifier: return ["com.apple.controlcenter.MagnifierModule", "com.apple.magnifier"]
        }
    }
}

private struct LockQuickHit: Identifiable {
    let filePath: String
    let keyPath: String
    let valueDescription: String
    var id: String { filePath + "|" + keyPath }
}

struct LockScreenQuickActionsView: View {
    @EnvironmentObject private var mgr: ErosionManager

    @AppStorage("gestaltplus_lock_quick_left") private var leftRaw = LockQuickControl.flashlight.rawValue
    @AppStorage("gestaltplus_lock_quick_right") private var rightRaw = LockQuickControl.camera.rawValue

    @State private var isBusy = false
    @State private var statusNote = "まだ走査していません"
    @State private var hits: [LockQuickHit] = []
    @State private var logLines: [String] = []
    @State private var hasBackup = false

    private var left: LockQuickControl { LockQuickControl(rawValue: leftRaw) ?? .flashlight }
    private var right: LockQuickControl { LockQuickControl(rawValue: rightRaw) ?? .camera }

    private static var backupDir: URL {
        URL.documentsDirectory.appendingPathComponent("LockQuickActionsBackup", isDirectory: true)
    }
    private static var manifestURL: URL {
        backupDir.appendingPathComponent("manifest.json")
    }

    var body: some View {
        List {
            Section {
                // プレビュー（見た目の確認用。実機のロック画面表示を保証するものではない）
                HStack {
                    quickButtonPreview(left)
                    Spacer()
                    VStack(spacing: 2) {
                        Text("ロック画面プレビュー")
                            .font(.caption.weight(.semibold))
                        Text("下部両端の配置イメージ")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    quickButtonPreview(right)
                }
                .padding(.vertical, 6)

                Button {
                    leftRaw = LockQuickControl.flashlight.rawValue
                    rightRaw = LockQuickControl.camera.rawValue
                } label: {
                    Label("iPhone風プリセット（左=懐中電灯、右=カメラ）", systemImage: "iphone")
                }

                Picker("左ボタン", selection: $leftRaw) {
                    ForEach(LockQuickControl.allCases) { control in
                        Label(control.title, systemImage: control.symbol).tag(control.rawValue)
                    }
                }
                Picker("右ボタン", selection: $rightRaw) {
                    ForEach(LockQuickControl.allCases) { control in
                        Label(control.title, systemImage: control.symbol).tag(control.rawValue)
                    }
                }
            } header: {
                HeaderLabel("両端ボタンの選択", symbol: "rectangle.bottomthird.inset.filled")
            } footer: {
                Text("利用不可（iPad・実機確定）：2.0.2 実機ログで PosterBoard 走査182件中、クイックアクション設定構造は無く、発見は無関係キー5件のみでした。iPad には両端ボタンの設定実体が無いため、選択しても表示されません。走査とログコピーは確認用に残しています。")
            }

            Section {
                HStack(spacing: 10) {
                    Image(systemName: hits.isEmpty ? "magnifyingglass.circle" : "checkmark.shield.fill")
                        .foregroundStyle(hits.isEmpty ? .orange : .green)
                        .font(.title3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(hits.isEmpty ? "関連設定は未発見" : "関連設定 \(hits.count) 件を発見")
                            .font(.subheadline.weight(.semibold))
                        Text(statusNote)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if isBusy { ProgressView() }
                }
                .padding(.vertical, 2)

                Button {
                    Task { await scan() }
                } label: {
                    Label("実機の設定を走査", systemImage: "magnifyingglass")
                }
                .disabled(isBusy)

                Button {
                    Task { await apply() }
                } label: {
                    Label("走査のみ（書き込みは行いません）", systemImage: "magnifyingglass")
                }
                .disabled(isBusy)
                .fontWeight(.semibold)

                if hasBackup {
                    Button(role: .destructive) {
                        Task { await restoreBackup() }
                    } label: {
                        Label("初回バックアップへ復元（純正に戻す）", systemImage: "arrow.counterclockwise")
                    }
                    .disabled(isBusy)
                }

                Button {
                    UIPasteboard.general.string = fullLogText()
                    Haptic.shared.notify(.success)
                } label: {
                    Label("ログを全部コピー", systemImage: "doc.on.doc")
                }
            } header: {
                HeaderLabel("適用と復元", symbol: "wrench.and.screwdriver")
            } footer: {
                Text("実機確定により、この画面は利用不可の整理表示です。走査は確認用で、書き込みは行いません（形式を捏造して壁紙ストアを壊さないため）。ログコピーは残しています。")
            }

            if !hits.isEmpty {
                Section {
                    ForEach(hits.prefix(50)) { hit in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(hit.keyPath)
                                .font(.caption.weight(.semibold))
                            Text("\(hit.valueDescription)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Text(hit.filePath)
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                                .lineLimit(2)
                                .truncationMode(.middle)
                        }
                    }
                } header: {
                    HeaderLabel("発見した関連設定", symbol: "list.bullet.rectangle")
                }
            }
        }
        .navigationTitle("ロック画面の両端ボタン")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            hasBackup = fm.fileExists(atPath: Self.manifestURL.path)
            if hits.isEmpty && !isBusy {
                Task { await scan() }
            }
        }
    }

    @ViewBuilder
    private func quickButtonPreview(_ control: LockQuickControl) -> some View {
        VStack(spacing: 4) {
            ZStack {
                Circle()
                    .fill(Color.secondary.opacity(0.25))
                    .frame(width: 52, height: 52)
                if control == .none {
                    Image(systemName: "plus")
                        .foregroundStyle(.secondary)
                } else {
                    Image(systemName: control.symbol)
                        .font(.title3)
                }
            }
            Text(control.title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - ログ

    private func appendLog(_ line: String) {
        logLines.append(line)
        if logLines.count > 300 { logLines.removeFirst(logLines.count - 300) }
    }

    private func fullLogText() -> String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        var lines = [
            "Gestalt+ \(version) (build \(build)) ロック画面両端ボタン ログ",
            "選択: 左=\(left.title) 右=\(right.title)",
            "状態: \(statusNote)",
            "発見件数: \(hits.count)"
        ]
        for hit in hits.prefix(100) {
            lines.append("発見: \(hit.keyPath) = \(hit.valueDescription) @ \(hit.filePath)")
        }
        lines.append(contentsOf: logLines)
        return lines.joined(separator: "\n")
    }

    // MARK: - 走査対象

    private func candidatePlistPaths() async -> [String] {
        var paths: [String] = []

        // SpringBoard / PosterBoard の設定 plist
        let prefsDir = "/private/var/mobile/Library/Preferences"
        _ = await wq.grantAccessAsync(path: prefsDir, requireWrite: true)
        for name in ["com.apple.springboard.plist", "com.apple.PosterBoard.plist",
                     "com.apple.cover-sheet.plist", "com.apple.coversheet.plist"] {
            let path = prefsDir + "/" + name
            if fm.fileExists(atPath: path) { paths.append(path) }
        }

        // PosterBoard コンテナのロック画面構成（configurations 配下の plist）
        let containerPath = fsHandlers.getContainerPath(forMatch: "com.apple.PosterBoard")
        appendLog("PosterBoardコンテナ: \(containerPath.isEmpty ? "未発見" : containerPath)")
        if !containerPath.isEmpty {
            let grant = await wq.grantAccessAsync(path: containerPath, requireWrite: true)
            appendLog("PosterBoard認可: \(grant.0) code=\(grant.1) \(grant.2)")
            let storeRoot = URL(fileURLWithPath: containerPath)
                .appendingPathComponent("Library/Application Support/PRBPosterExtensionDataStore")
            if let enumerator = fm.enumerator(
                at: storeRoot,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
            ) {
                var scanned = 0
                for case let url as URL in enumerator {
                    let path = url.path
                    // ロック画面構成（configurations）配下の plist だけを対象にする。
                    guard path.contains("/configurations/"), path.hasSuffix(".plist") else { continue }
                    let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                    guard size > 0, size < 2 * 1024 * 1024 else { continue }
                    paths.append(path)
                    scanned += 1
                    if scanned >= 400 { break }
                }
            }
        }
        appendLog("走査対象plist: \(paths.count)件")
        return paths
    }

    private static let searchTerms = [
        "quickaction", "quick_action", "lockscreencontrol", "lock_screen_control",
        "coversheet", "flashlight", "torch"
    ]

    private func collectHits(in object: Any, keyPath: String, filePath: String, into hits: inout [LockQuickHit]) {
        if let dict = object as? [String: Any] {
            for (key, value) in dict {
                let childPath = keyPath.isEmpty ? key : keyPath + "." + key
                let lowered = key.lowercased()
                if Self.searchTerms.contains(where: { lowered.contains($0) }) {
                    hits.append(LockQuickHit(
                        filePath: filePath,
                        keyPath: childPath,
                        valueDescription: String(describing: value).prefix(160).description
                    ))
                }
                collectHits(in: value, keyPath: childPath, filePath: filePath, into: &hits)
            }
        } else if let array = object as? [Any] {
            for (index, value) in array.enumerated() {
                collectHits(in: value, keyPath: keyPath + "[\(index)]", filePath: filePath, into: &hits)
                if hits.count > 500 { return }
            }
        } else if let string = object as? String {
            let lowered = string.lowercased()
            if Self.searchTerms.contains(where: { lowered.contains($0) }) {
                hits.append(LockQuickHit(
                    filePath: filePath,
                    keyPath: keyPath,
                    valueDescription: string.prefix(160).description
                ))
            }
        }
    }

    private func scan() async {
        isBusy = true
        defer { isBusy = false }
        appendLog("走査開始")
        let paths = await candidatePlistPaths()
        var found: [LockQuickHit] = []
        for path in paths {
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
                  let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)
            else { continue }
            collectHits(in: object, keyPath: "", filePath: path, into: &found)
            if found.count > 500 { break }
        }
        hits = found
        statusNote = found.isEmpty
            ? "クイックアクション関連の設定が見つかりませんでした。iPad では純正で制限されている可能性があります"
            : "関連設定を \(found.count) 件発見しました。適用で書き換えを試みます"
        appendLog("走査完了: 発見 \(found.count)件")
    }

    // MARK: - 適用

    /// 既存構造の中だけを書き換える。左／右が分かるキーでは識別子文字列を置換し、
    /// 有効化フラグらしい真偽値は選択に応じて切り替える。形式が合わない値は触らない。
    private func mutate(_ object: Any, keyPath: String) -> (Any, Int) {
        var changes = 0
        if var dict = object as? [String: Any] {
            for (key, value) in dict {
                let childPath = keyPath.isEmpty ? key : keyPath + "." + key
                let loweredKey = key.lowercased()
                let isQuickKey = Self.searchTerms.contains(where: { loweredKey.contains($0) })

                if isQuickKey, let string = value as? String,
                   string.contains("."), !string.contains(" ") {
                    // 識別子らしい文字列だけ置換する
                    let isLeft = loweredKey.contains("left") || loweredKey.contains("leading") || loweredKey.contains("first")
                    let isRight = loweredKey.contains("right") || loweredKey.contains("trailing") || loweredKey.contains("second")
                    let chosen = isLeft ? left : (isRight ? right : nil)
                    if let chosen, let replacement = chosen.identifierCandidates.first, string != replacement {
                        dict[key] = replacement
                        changes += 1
                        continue
                    }
                }
                if isQuickKey, let bool = value as? Bool,
                   loweredKey.contains("enable") || loweredKey.contains("show") || loweredKey.contains("visible") {
                    let desired = !(left == .none && right == .none)
                    if bool != desired {
                        dict[key] = desired
                        changes += 1
                        continue
                    }
                }
                let (newValue, childChanges) = mutate(value, keyPath: childPath)
                if childChanges > 0 {
                    dict[key] = newValue
                    changes += childChanges
                }
            }
            return (dict, changes)
        }
        if var array = object as? [Any] {
            for index in array.indices {
                let (newValue, childChanges) = mutate(array[index], keyPath: keyPath + "[\(index)]")
                if childChanges > 0 {
                    array[index] = newValue
                    changes += childChanges
                }
            }
            return (array, changes)
        }
        return (object, 0)
    }

    private func backupName(for path: String) -> String {
        let digest = SHA256.hash(data: Data(path.utf8)).map { String(format: "%02x", $0) }.joined()
        return String(digest.prefix(16)) + "-" + URL(fileURLWithPath: path).lastPathComponent
    }

    private func ensureFirstBackup(path: String, data: Data) {
        try? fm.createDirectory(at: Self.backupDir, withIntermediateDirectories: true)
        let backupURL = Self.backupDir.appendingPathComponent(backupName(for: path))
        if !fm.fileExists(atPath: backupURL.path) {
            try? data.write(to: backupURL, options: .atomic)
            mgExcludeFromCloudBackup(backupURL)
        }
        // manifest: バックアップ名 -> 元パス（初回分を上書きしない）
        var manifest: [String: String] = [:]
        if let existing = try? Data(contentsOf: Self.manifestURL),
           let decoded = try? JSONSerialization.jsonObject(with: existing) as? [String: String] {
            manifest = decoded
        }
        if manifest[backupURL.lastPathComponent] == nil {
            manifest[backupURL.lastPathComponent] = path
            if let encoded = try? JSONSerialization.data(withJSONObject: manifest, options: [.sortedKeys]) {
                try? encoded.write(to: Self.manifestURL, options: .atomic)
                mgExcludeFromCloudBackup(Self.manifestURL)
            }
        }
        hasBackup = fm.fileExists(atPath: Self.manifestURL.path)
    }

    private func apply() async {
        isBusy = true
        defer { isBusy = false }
        appendLog("走査開始（利用不可・書き込みなし）: 左=\(left.title) 右=\(right.title)")
        await scan()
        statusNote = "利用不可（実機確定）：クイックアクション設定構造が無いため書き込みは行いません。走査結果はログに残ります"
        return
        let targetFiles = Array(Set(hits.map(\.filePath))).sorted()
        guard !targetFiles.isEmpty else {
            statusNote = "関連設定が見つからないため書き込みは行っていません。選択は保存済みです。ログをコピーして送ってください"
            Alertinator.shared.alert(
                title: "関連設定が見つかりませんでした",
                body: "【段階：対象設定の走査】PosterBoard／SpringBoard 設定の中にクイックアクション関連の設定がありませんでした。iPad では純正で制限されている可能性があります。選択（左=\(left.title)／右=\(right.title)）は保存済みです。「ログを全部コピー」で詳細を送ってください。",
                actionLabel: "ログを全部コピー",
                action: { UIPasteboard.general.string = fullLogText() }
            )
            return
        }

        var writtenFiles = 0
        var totalChanges = 0
        var failures: [String] = []
        for path in targetFiles {
            let url = URL(fileURLWithPath: path)
            guard let original = try? Data(contentsOf: url),
                  let object = try? PropertyListSerialization.propertyList(from: original, options: [], format: nil)
            else {
                failures.append("読み込み失敗: \(path)")
                continue
            }
            let (mutated, changes) = mutate(object, keyPath: "")
            guard changes > 0 else {
                appendLog("変更なし（形式が合わない）: \(path)")
                continue
            }
            guard let newData = try? PropertyListSerialization.data(fromPropertyList: mutated, format: .binary, options: 0),
                  newData.count > 0 else {
                failures.append("生成失敗: \(path)")
                continue
            }
            ensureFirstBackup(path: path, data: original)
            // 変更前スナップショット
            let preURL = URL.documentsDirectory.appendingPathComponent("PreApplyLockQuick-\(backupName(for: path))")
            try? original.write(to: preURL, options: .atomic)
            mgExcludeFromCloudBackup(preURL)

            let res = writeFileAtomically(newData, to: url, createIfMissing: true)
            appendLog("書き込み: \(path) 結果=\(res.0) \(res.1)")
            guard res.0 else {
                failures.append(res.1)
                continue
            }
            let readback = try? Data(contentsOf: url)
            guard readback == newData else {
                _ = writeFileAtomically(original, to: url, createIfMissing: true)
                failures.append("【段階：読回検証】一致しなかったため戻しました: \(path)")
                continue
            }
            writtenFiles += 1
            totalChanges += changes
        }

        if writtenFiles > 0 {
            statusNote = "\(writtenFiles) ファイル・\(totalChanges) か所を書き換え、読回検証まで完了しました"
            Alertinator.shared.alert(
                title: "両端ボタンの設定を書き込みました",
                body: "左=\(left.title)／右=\(right.title) で \(writtenFiles) ファイルを書き換えました。反映には Respring／再起動が必要な場合があります。iPad 実機のロック画面下部両端に表示されるか確認してください（表示されるかは未確認です）。",
                actionLabel: "今すぐ Respring",
                action: { mgr.shouldRespring = true }
            )
        } else {
            statusNote = "書き換え可能な形式の設定がありませんでした"
            Alertinator.shared.alert(
                title: "書き換えできませんでした",
                body: "【段階：書き込み】関連設定は見つかりましたが、形式が合わず安全に書き換えられませんでした。\(failures.first ?? "")「ログを全部コピー」で詳細を送ってください。",
                actionLabel: "ログを全部コピー",
                action: { UIPasteboard.general.string = fullLogText() }
            )
        }
        await scan()
    }

    private func restoreBackup() async {
        isBusy = true
        defer { isBusy = false }
        guard let manifestData = try? Data(contentsOf: Self.manifestURL),
              let manifest = try? JSONSerialization.jsonObject(with: manifestData) as? [String: String],
              !manifest.isEmpty else {
            statusNote = "初回バックアップが見つかりません"
            return
        }
        var restored = 0
        var failures: [String] = []
        for (backupName, originalPath) in manifest.sorted(by: { $0.key < $1.key }) {
            let backupURL = Self.backupDir.appendingPathComponent(backupName)
            guard let data = try? Data(contentsOf: backupURL) else {
                failures.append("バックアップ読み込み失敗: \(backupName)")
                continue
            }
            let targetURL = URL(fileURLWithPath: originalPath)
            let current = try? Data(contentsOf: targetURL)
            let res = writeFileAtomically(data, to: targetURL, createIfMissing: true)
            appendLog("復元: \(originalPath) 結果=\(res.0) \(res.1)")
            if res.0, (try? Data(contentsOf: targetURL)) == data {
                restored += 1
            } else {
                if let current {
                    _ = writeFileAtomically(current, to: targetURL, createIfMissing: true)
                }
                failures.append(res.1)
            }
        }
        statusNote = restored > 0
            ? "\(restored) ファイルを初回バックアップへ復元しました"
            : "復元できませんでした"
        Alertinator.shared.alert(
            title: restored > 0 ? "純正に戻しました" : "復元に失敗しました",
            body: restored > 0
                ? "\(restored) ファイルを初めて変更する前の状態へ戻しました。反映には Respring／再起動が必要な場合があります。"
                : "【段階：復元】\(failures.first ?? "不明なエラー")「ログを全部コピー」で詳細を送ってください。",
            actionLabel: restored > 0 ? "今すぐ Respring" : "ログを全部コピー",
            action: {
                if restored > 0 {
                    mgr.shouldRespring = true
                } else {
                    UIPasteboard.general.string = fullLogText()
                }
            }
        )
        await scan()
    }
}
