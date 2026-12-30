//
//  ExternalRestoreView.swift
//  Erosion
//
//  1.2.0: 外部ツール形式のバックアップ復元。
//  対応形式:
//  - IconTweak2（.tar）: Info.plist（id / displayName / date / version /
//    groups / keychain）、Data.tar.gz、Group-<groupID>.tar.gz
//  - Apps Manager（.adbk = zip）: Binfo.plist（id）、<bundleID>/…、
//    <bundleID>.plist（→ Library/Preferences/）、
//    ___groups___/<groupID>/…、__private_info（キーチェーン警告）
//  - IconTweak フォルダ: フォルダ名 = bundleID、日時名ファイル = tar.gz、
//    <日時><groupID>.group、<日時>.plist（キーチェーン警告）
//
//  安全策:
//  - 取り込んだ内容はまず一時領域へ展開してプレビューし、確認後にのみ復元。
//  - 復元前に現行の Documents / Library/Preferences /
//    Library/Application Support を
//    Documents/PreRestoreSnapshots/<bundleID>_<日時>/ へコピー保存し、
//    失敗時はスナップショットから戻すボタンを出す。
//  - 保護 bundleID（Erosion 自身 / SpringBoard / PosterBoard /
//    Preferences）は拒否する。
//  - .. ・絶対パス・メタデータ・StoreKit・SystemData・tmp・
//    Library/Caches は除外する。全消去はせずマージ方式で、
//    既存ファイルは writeFileAtomically で原位書き込みする。
//  - キーチェーンは復元しない（警告表示のみ）。
//

import SwiftUI
import UniformTypeIdentifiers
import ZIPFoundation

struct ExternalRestoreView: View {
    @State private var showImporter = false
    @State private var isWorking = false
    @State private var plan: RestorePlan?
    @State private var logs: [String] = []
    @State private var showConfirm = false
    @State private var lastSnapshot: SnapshotRecord?

    private struct SnapshotRecord {
        let snapshotURL: URL
        let containerURL: URL
        let bundleID: String
    }

    var body: some View {
        List {
            Section {
                Button {
                    showImporter = true
                } label: {
                    HStack {
                        Label("バックアップを取り込む（ファイル／フォルダ）", systemImage: "square.and.arrow.down")
                        if isWorking {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(isWorking)
                Text("対応形式：IconTweak2（.tar）、Apps Manager（.adbk）、IconTweak フォルダ。取り込んだ内容は一時領域へ展開してプレビューし、確認後にのみ復元します。キーチェーンは復元しません。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                HeaderLabel("外部形式バックアップの復元", symbol: "arrow.counterclockwise.circle")
            }

            if let plan {
                Section {
                    LabeledContent("形式", value: plan.formatName)
                    LabeledContent("Bundle ID", value: plan.bundleID)
                    if let displayName = plan.displayName, !displayName.isEmpty {
                        LabeledContent("表示名", value: displayName)
                    }
                    if let dateText = plan.dateText, !dateText.isEmpty {
                        LabeledContent("バックアップ日時", value: dateText)
                    }
                    if let version = plan.version, !version.isEmpty {
                        LabeledContent("バージョン", value: version)
                    }
                    LabeledContent("本体データ", value: plan.mainDirectory == nil ? "なし" : "あり")
                    LabeledContent("Preferences", value: plan.preferencesFile == nil ? "（本体データ内）" : "あり")
                    if plan.groupDirectories.isEmpty {
                        LabeledContent("App Group", value: "なし")
                    } else {
                        ForEach(plan.groupDirectories, id: \.groupID) { group in
                            LabeledContent("App Group", value: group.groupID)
                        }
                    }
                    if plan.keychainWarning {
                        Label("キーチェーン情報が含まれていますが、復元はしません。ログイン状態などは引き継がれない場合があります。",
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    if let reason = Self.protectedBundleReason(plan.bundleID) {
                        Label(reason, systemImage: "nosign")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                    Button {
                        showConfirm = true
                    } label: {
                        Label("確認して復元する", systemImage: "arrow.counterclockwise")
                            .fontWeight(.semibold)
                    }
                    .disabled(isWorking || Self.protectedBundleReason(plan.bundleID) != nil)
                } header: {
                    HeaderLabel("内容プレビュー", symbol: "doc.text.magnifyingglass")
                } footer: {
                    Text("復元先は通常コンテナ、無ければ LiveContainer ゲストを自動で探します。App Group が見つからない場合はそのグループだけスキップしてログに残します。復元前に現行データのスナップショットを保存します。")
                }
            }

            if let lastSnapshot {
                Section {
                    Text("復元前スナップショット：\(lastSnapshot.snapshotURL.path)")
                        .font(.caption)
                        .textSelection(.enabled)
                    Button(role: .destructive) {
                        rollback(snapshot: lastSnapshot)
                    } label: {
                        Label("スナップショットから戻す", systemImage: "arrow.uturn.backward")
                    }
                    .disabled(isWorking)
                } header: {
                    HeaderLabel("ロールバック", symbol: "arrow.uturn.backward.circle")
                } footer: {
                    Text("復元結果がおかしい場合は、復元前の Documents / Library/Preferences / Library/Application Support をマージ方式で書き戻せます。")
                }
            }

            if !logs.isEmpty {
                Section {
                    ForEach(Array(logs.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                    }
                    Button("ログを消去") { logs = [] }
                } header: {
                    HeaderLabel("ログ", symbol: "terminal")
                }
            }
        }
        .navigationTitle("外部形式バックアップ復元")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.item, .folder],
                      allowsMultipleSelection: false) { result in
            handleImport(result)
        }
        .alert("復元しますか？", isPresented: $showConfirm) {
            Button("キャンセル", role: .cancel) {}
            Button("復元する", role: .destructive) {
                if let plan { restore(plan: plan) }
            }
        } message: {
            Text("対象アプリをマルチタスクから完全に終了してから実行してください。現行データはスナップショット保存後にマージ方式で上書きします（全消去はしません）。キーチェーンは復元しません。")
        }
    }

    // MARK: - 取り込み・形式判定

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            appendLog("取り込み失敗：\(error.localizedDescription)")
        case .success(let urls):
            guard let url = urls.first else { return }
            isWorking = true
            plan = nil
            Task.detached(priority: .userInitiated) {
                do {
                    let parsed = try ExternalRestoreEngine.parseImport(url)
                    await MainActor.run {
                        plan = parsed
                        isWorking = false
                        appendLog("形式判定：\(parsed.formatName)／\(parsed.bundleID)")
                    }
                } catch {
                    await MainActor.run {
                        isWorking = false
                        appendLog("形式判定失敗：\(error.localizedDescription)")
                    }
                }
            }
        }
    }

    // MARK: - 復元

    private func restore(plan: RestorePlan) {
        isWorking = true
        Task.detached(priority: .userInitiated) {
            let outcome = ExternalRestoreEngine.restore(plan: plan)
            await MainActor.run {
                isWorking = false
                for line in outcome.logs { appendLog(line) }
                if let snapshot = outcome.snapshot {
                    lastSnapshot = SnapshotRecord(snapshotURL: snapshot.snapshotURL,
                                                  containerURL: snapshot.containerURL,
                                                  bundleID: plan.bundleID)
                }
                if outcome.succeeded {
                    Haptic.shared.notify(.success)
                    Alertinator.shared.alert(
                        title: "復元が完了しました",
                        body: "対象アプリを起動して内容を確認してください。おかしい場合はこの画面の「スナップショットから戻す」で復元前へ戻せます。"
                    )
                } else {
                    Haptic.shared.notify(.error)
                    Alertinator.shared.alert(
                        title: "復元に失敗しました",
                        body: "ログを確認してください。スナップショットが保存されている場合は「スナップショットから戻す」で復元前へ戻せます。"
                    )
                }
            }
        }
    }

    private func rollback(snapshot: SnapshotRecord) {
        isWorking = true
        Task.detached(priority: .userInitiated) {
            let outcome = ExternalRestoreEngine.rollback(snapshotURL: snapshot.snapshotURL,
                                                         containerURL: snapshot.containerURL)
            await MainActor.run {
                isWorking = false
                for line in outcome.logs { appendLog(line) }
                if outcome.succeeded {
                    Haptic.shared.notify(.success)
                } else {
                    Haptic.shared.notify(.error)
                }
            }
        }
    }

    private func appendLog(_ line: String) {
        logs.append(line)
    }

    nonisolated static func protectedBundleReason(_ bundleID: String) -> String? {
        let lower = bundleID.lowercased()
        let own = (Bundle.main.bundleIdentifier ?? "").lowercased()
        if !own.isEmpty && lower == own {
            return "Erosion 自身のデータは復元できません。"
        }
        let protectedIDs: Set<String> = [
            "com.apple.springboard",
            "com.apple.posterboard",
            "com.apple.preferences",
        ]
        if protectedIDs.contains(lower) {
            return "保護対象（\(bundleID)）のため復元を拒否します。"
        }
        return nil
    }
}

// MARK: - 復元プラン

nonisolated struct RestoreGroup: Sendable {
    let groupID: String
    let directory: URL
}

nonisolated struct RestorePlan: Sendable {
    let formatName: String
    let bundleID: String
    let displayName: String?
    let dateText: String?
    let version: String?
    let keychainWarning: Bool
    let mainDirectory: URL?
    let preferencesFile: URL?
    let groupDirectories: [RestoreGroup]
    let stagingDirectory: URL
}

// MARK: - エンジン

nonisolated enum ExternalRestoreEngine {
    nonisolated struct RestoreOutcome: Sendable {
        let succeeded: Bool
        let logs: [String]
        let snapshot: (snapshotURL: URL, containerURL: URL)?
    }

    private static func error(_ message: String) -> NSError {
        NSError(domain: "Erosion.ExternalRestore", code: 1,
                userInfo: [NSLocalizedDescriptionKey: message])
    }

    // MARK: 形式判定と一時展開

    static func parseImport(_ sourceURL: URL) throws -> RestorePlan {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if accessed { sourceURL.stopAccessingSecurityScopedResource() }
        }
        let staging = fm.temporaryDirectory
            .appendingPathComponent("external-restore-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)

        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: sourceURL.path, isDirectory: &isDir) else {
            throw error("取り込んだ項目が見つかりません。")
        }
        if isDir.boolValue {
            return try parseIconTweakFolder(sourceURL, staging: staging)
        }
        let ext = sourceURL.pathExtension.lowercased()
        if ext == "adbk" || ext == "zip" {
            return try parseAppsManager(sourceURL, staging: staging)
        }
        if ext == "tar" {
            return try parseIconTweak2(sourceURL, staging: staging)
        }
        throw error("対応していない形式です（.tar / .adbk / IconTweak フォルダのみ）。")
    }

    private static func parseIconTweak2(_ tarURL: URL, staging: URL) throws -> RestorePlan {
        let root = staging.appendingPathComponent("root", isDirectory: true)
        try extractArchive(tarURL, to: root)
        guard let infoURL = findFile(named: "Info.plist", under: root),
              let info = readPlistDict(infoURL),
              let bundleID = stringValue(info["id"]) ?? stringValue(info["bundleID"]),
              !bundleID.isEmpty else {
            throw error("IconTweak2 形式ではありません（Info.plist の id がありません）。")
        }
        let base = infoURL.deletingLastPathComponent()
        var mainDirectory: URL?
        let dataArchive = base.appendingPathComponent("Data.tar.gz")
        if fm.fileExists(atPath: dataArchive.path) {
            let dest = staging.appendingPathComponent("data", isDirectory: true)
            try extractArchive(dataArchive, to: dest)
            mainDirectory = dest
        }
        var groups: [RestoreGroup] = []
        for groupID in groupIDs(from: info["groups"]) {
            let archive = base.appendingPathComponent("Group-\(groupID).tar.gz")
            guard fm.fileExists(atPath: archive.path) else { continue }
            let dest = staging.appendingPathComponent("group-\(groups.count)", isDirectory: true)
            try extractArchive(archive, to: dest)
            groups.append(RestoreGroup(groupID: groupID, directory: dest))
        }
        // Info.plist に無くても Group-*.tar.gz があれば拾う。
        if groups.isEmpty {
            let children = (try? fm.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)) ?? []
            for child in children where child.lastPathComponent.hasPrefix("Group-")
                && child.lastPathComponent.hasSuffix(".tar.gz") {
                let groupID = String(child.lastPathComponent
                    .dropFirst("Group-".count).dropLast(".tar.gz".count))
                let dest = staging.appendingPathComponent("group-\(groups.count)", isDirectory: true)
                try extractArchive(child, to: dest)
                groups.append(RestoreGroup(groupID: groupID, directory: dest))
            }
        }
        let keychain = boolValue(info["keychain"]) ?? (info["keychain"] != nil)
        return RestorePlan(
            formatName: "IconTweak2",
            bundleID: bundleID,
            displayName: stringValue(info["displayName"]),
            dateText: dateText(info["date"]),
            version: stringValue(info["version"]),
            keychainWarning: keychain,
            mainDirectory: mainDirectory,
            preferencesFile: nil,
            groupDirectories: groups,
            stagingDirectory: staging
        )
    }

    private static func parseAppsManager(_ zipURL: URL, staging: URL) throws -> RestorePlan {
        let root = staging.appendingPathComponent("root", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        try fm.unzipItem(at: zipURL, to: root)
        guard let binfoURL = findFile(named: "Binfo.plist", under: root),
              let binfo = readPlistDict(binfoURL),
              let bundleID = stringValue(binfo["id"]) ?? stringValue(binfo["bundleID"]),
              !bundleID.isEmpty else {
            throw error("Apps Manager 形式ではありません（Binfo.plist の id がありません）。")
        }
        let base = binfoURL.deletingLastPathComponent()
        let mainCandidate = base.appendingPathComponent(bundleID, isDirectory: true)
        var isDir: ObjCBool = false
        let mainDirectory = fm.fileExists(atPath: mainCandidate.path, isDirectory: &isDir) && isDir.boolValue
            ? mainCandidate : nil
        let prefsCandidate = base.appendingPathComponent("\(bundleID).plist")
        let preferencesFile = fm.fileExists(atPath: prefsCandidate.path) ? prefsCandidate : nil
        var groups: [RestoreGroup] = []
        let groupsRoot = base.appendingPathComponent("___groups___", isDirectory: true)
        let groupChildren = (try? fm.contentsOfDirectory(at: groupsRoot, includingPropertiesForKeys: nil)) ?? []
        for child in groupChildren {
            var childIsDir: ObjCBool = false
            if fm.fileExists(atPath: child.path, isDirectory: &childIsDir), childIsDir.boolValue {
                groups.append(RestoreGroup(groupID: child.lastPathComponent, directory: child))
            }
        }
        let keychain = fm.fileExists(atPath: base.appendingPathComponent("__private_info").path)
        return RestorePlan(
            formatName: "Apps Manager",
            bundleID: bundleID,
            displayName: stringValue(binfo["displayName"]) ?? stringValue(binfo["name"]),
            dateText: dateText(binfo["date"]),
            version: stringValue(binfo["version"]),
            keychainWarning: keychain,
            mainDirectory: mainDirectory,
            preferencesFile: preferencesFile,
            groupDirectories: groups,
            stagingDirectory: staging
        )
    }

    private static func parseIconTweakFolder(_ folderURL: URL, staging: URL) throws -> RestorePlan {
        let bundleID = folderURL.lastPathComponent
        guard bundleID.contains(".") else {
            throw error("IconTweak フォルダ形式ではありません（フォルダ名が bundleID ではありません）。")
        }
        let children = try fm.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: nil)
        let groupFiles = children.filter { $0.lastPathComponent.hasSuffix(".group") }
        var datePrefix: String?
        var groups: [RestoreGroup] = []
        for groupFile in groupFiles {
            let stem = String(groupFile.lastPathComponent.dropLast(".group".count))
            guard let range = stem.range(of: "group.") else { continue }
            let prefix = String(stem[..<range.lowerBound])
            let groupID = String(stem[range.lowerBound...])
            if datePrefix == nil { datePrefix = prefix }
            let dest = staging.appendingPathComponent("group-\(groups.count)", isDirectory: true)
            try extractArchive(groupFile, to: dest)
            groups.append(RestoreGroup(groupID: groupID, directory: dest))
        }
        // 本体：日時名ファイル（拡張子なし、または .tar.gz）
        var mainArchive: URL?
        if let datePrefix {
            for candidateName in [datePrefix, datePrefix + ".tar.gz"] {
                let candidate = folderURL.appendingPathComponent(candidateName)
                if fm.fileExists(atPath: candidate.path) {
                    mainArchive = candidate
                    break
                }
            }
        }
        if mainArchive == nil {
            // 日時らしい名前（数字を含む拡張子なしファイル）を探す。
            mainArchive = children.first { child in
                let name = child.lastPathComponent
                return child.pathExtension.isEmpty
                    && name.rangeOfCharacter(from: .decimalDigits) != nil
            }
            if let mainArchive {
                datePrefix = mainArchive.lastPathComponent
            }
        }
        guard let mainArchive else {
            throw error("IconTweak フォルダ形式ではありません（日時名の本体ファイルが見つかりません）。")
        }
        let mainDest = staging.appendingPathComponent("data", isDirectory: true)
        try extractArchive(mainArchive, to: mainDest)
        let keychain = datePrefix.map {
            fm.fileExists(atPath: folderURL.appendingPathComponent($0 + ".plist").path)
        } ?? false
        return RestorePlan(
            formatName: "IconTweak フォルダ",
            bundleID: bundleID,
            displayName: nil,
            dateText: datePrefix,
            version: nil,
            keychainWarning: keychain,
            mainDirectory: mainDest,
            preferencesFile: nil,
            groupDirectories: groups,
            stagingDirectory: staging
        )
    }

    // MARK: 復元本体

    static func restore(plan: RestorePlan) -> RestoreOutcome {
        var logs: [String] = []
        if let reason = ExternalRestoreView.protectedBundleReason(plan.bundleID) {
            return RestoreOutcome(succeeded: false, logs: [reason], snapshot: nil)
        }

        // 復元先の解決：通常コンテナ → LiveContainer ゲスト
        var containerURL: URL?
        var liveContainerGuest: (guestURL: URL, isolateAppGroup: Bool, hostURL: URL)?
        if let normal = resolveAppContainer(bundleID: plan.bundleID) {
            containerURL = normal
            logs.append("通常コンテナを発見：\(normal.path)")
        } else if let guest = resolveLiveContainerGuest(bundleID: plan.bundleID) {
            containerURL = guest.guestURL
            liveContainerGuest = guest
            logs.append("LiveContainer ゲストを発見：\(guest.guestURL.path)（App Group 分離：\(guest.isolateAppGroup ? "あり" : "なし")）")
        }
        guard let containerURL else {
            logs.append("復元先コンテナが見つかりません。対象アプリを一度起動してから再試行してください。")
            return RestoreOutcome(succeeded: false, logs: logs, snapshot: nil)
        }

        _ = wq.grantAccess(path: containerURL.path, requireWrite: true)

        // 復元前スナップショット
        let snapshotURL = makeSnapshot(containerURL: containerURL, bundleID: plan.bundleID, logs: &logs)
        let snapshotRecord = snapshotURL.map { (snapshotURL: $0, containerURL: containerURL) }

        var succeeded = true
        if let mainDirectory = plan.mainDirectory {
            let result = mergeDirectory(from: mainDirectory, to: containerURL, logs: &logs)
            succeeded = succeeded && result
        } else {
            logs.append("本体データが無いため、本体の復元はスキップしました。")
        }
        if let preferencesFile = plan.preferencesFile {
            let dest = containerURL
                .appendingPathComponent("Library/Preferences", isDirectory: true)
                .appendingPathComponent("\(plan.bundleID).plist")
            if writeFile(from: preferencesFile, to: dest, logs: &logs) {
                logs.append("Preferences を復元：\(dest.path)")
            } else {
                succeeded = false
            }
        }

        for group in plan.groupDirectories {
            var groupURL: URL?
            if let guest = liveContainerGuest, guest.isolateAppGroup {
                // 分離あり：ゲスト側の AppGroup 領域へ
                let candidate = guest.hostURL
                    .appendingPathComponent("Documents/Data/AppGroup", isDirectory: true)
                    .appendingPathComponent(group.groupID, isDirectory: true)
                try? fm.createDirectory(at: candidate, withIntermediateDirectories: true)
                groupURL = candidate
            } else {
                groupURL = resolveAppGroupContainer(groupID: group.groupID)
            }
            guard let groupURL else {
                logs.append("App Group「\(group.groupID)」のコンテナが見つからないためスキップしました。")
                continue
            }
            _ = wq.grantAccess(path: groupURL.path, requireWrite: true)
            logs.append("App Group「\(group.groupID)」へ復元：\(groupURL.path)")
            let result = mergeDirectory(from: group.directory, to: groupURL, logs: &logs)
            succeeded = succeeded && result
        }

        if plan.keychainWarning {
            logs.append("キーチェーンは復元していません。")
        }
        logs.append(succeeded ? "復元完了" : "復元中に失敗がありました")
        return RestoreOutcome(succeeded: succeeded, logs: logs, snapshot: snapshotRecord)
    }

    static func rollback(snapshotURL: URL, containerURL: URL) -> RestoreOutcome {
        var logs: [String] = []
        _ = wq.grantAccess(path: containerURL.path, requireWrite: true)
        let ok = mergeDirectory(from: snapshotURL, to: containerURL, logs: &logs,
                                allowExcludedTopLevel: true)
        logs.append(ok ? "スナップショットから戻しました" : "ロールバック中に失敗がありました")
        return RestoreOutcome(succeeded: ok, logs: logs, snapshot: nil)
    }

    // MARK: コンテナ解決

    private static func resolveAppContainer(bundleID: String) -> URL? {
        let direct = fsHandlers.getContainerPath(forMatch: bundleID)
        if !direct.isEmpty {
            return URL(fileURLWithPath: direct)
        }
        for path in fsHandlers.getDirPaths(FSURL.appContainers.path) {
            let url = URL(fileURLWithPath: path)
            if let found = getBIDFromXattr(url),
               found.caseInsensitiveCompare(bundleID) == .orderedSame {
                return url
            }
        }
        return nil
    }

    private static func resolveAppGroupContainer(groupID: String) -> URL? {
        let direct = fsHandlers.getContainerPath(at: FSURL.appGroup, forMatch: groupID)
        if !direct.isEmpty {
            return URL(fileURLWithPath: direct)
        }
        for path in fsHandlers.getDirPaths(FSURL.appGroup.path) {
            let url = URL(fileURLWithPath: path)
            if let found = getBIDFromXattr(url),
               found.caseInsensitiveCompare(groupID) == .orderedSame {
                return url
            }
        }
        return nil
    }

    private static func resolveLiveContainerGuest(bundleID: String)
        -> (guestURL: URL, isolateAppGroup: Bool, hostURL: URL)? {
        for path in fsHandlers.getDirPaths(FSURL.appContainers.path) {
            let hostURL = URL(fileURLWithPath: path)
            guard let identifier = getBIDFromXattr(hostURL),
                  identifier.lowercased().contains("livecontainer") else {
                continue
            }
            _ = wq.grantAccess(path: hostURL.path, requireWrite: false)
            let applicationsRoot = hostURL
                .appendingPathComponent("Documents/Data/Application", isDirectory: true)
            let guests = (try? fm.contentsOfDirectory(at: applicationsRoot,
                                                      includingPropertiesForKeys: nil)) ?? []
            for guestURL in guests {
                let infoURL = guestURL.appendingPathComponent("LCContainerInfo.plist")
                guard let info = readPlistDict(infoURL),
                      let appIdentifier = stringValue(info["appIdentifier"]),
                      appIdentifier.caseInsensitiveCompare(bundleID) == .orderedSame else {
                    continue
                }
                let isolate = boolValue(info["isolateAppGroup"]) ?? false
                return (guestURL, isolate, hostURL)
            }
        }
        return nil
    }

    // MARK: スナップショット・マージ

    private static func makeSnapshot(containerURL: URL, bundleID: String,
                                     logs: inout [String]) -> URL? {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = formatter.string(from: Date())
        let snapshotURL = URL.documentsDirectory
            .appendingPathComponent("PreRestoreSnapshots", isDirectory: true)
            .appendingPathComponent("\(bundleID)_\(stamp)", isDirectory: true)
        do {
            try fm.createDirectory(at: snapshotURL, withIntermediateDirectories: true)
            mgExcludeFromCloudBackup(snapshotURL)
            for relative in ["Documents", "Library/Preferences", "Library/Application Support"] {
                let source = containerURL.appendingPathComponent(relative, isDirectory: true)
                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: source.path, isDirectory: &isDir), isDir.boolValue else {
                    continue
                }
                let dest = snapshotURL.appendingPathComponent(relative, isDirectory: true)
                try fm.createDirectory(at: dest.deletingLastPathComponent(),
                                       withIntermediateDirectories: true)
                _ = mergeDirectory(from: source, to: dest, logs: &logs,
                                   allowExcludedTopLevel: true, quiet: true)
            }
            logs.append("復元前スナップショットを保存：\(snapshotURL.path)")
            return snapshotURL
        } catch {
            logs.append("スナップショット保存に失敗しました：\(error.localizedDescription)")
            return nil
        }
    }

    /// 除外対象の相対パスか（..・絶対パス・メタデータ・StoreKit・
    /// SystemData・tmp・Library/Caches）。
    private static func isExcludedRelativePath(_ relative: String) -> Bool {
        if relative.hasPrefix("/") { return true }
        let components = relative.split(separator: "/").map(String.init)
        if components.contains("..") { return true }
        guard let first = components.first else { return true }
        if ["tmp", "StoreKit", "SystemData"].contains(first) { return true }
        if components.count >= 2, components[0] == "Library", components[1] == "Caches" {
            return true
        }
        let last = components.last ?? ""
        if last == ".com.apple.mobile_container_manager.metadata.plist"
            || last.hasSuffix(".metadata.plist") {
            return true
        }
        return false
    }

    /// マージ方式でコピーする（全消去しない）。既存ファイルは
    /// writeFileAtomically で原位書き込みする。
    @discardableResult
    private static func mergeDirectory(from source: URL, to destination: URL,
                                       logs: inout [String],
                                       allowExcludedTopLevel: Bool = false,
                                       quiet: Bool = false) -> Bool {
        var succeeded = true
        var copied = 0
        var skipped = 0
        guard let enumerator = fm.enumerator(at: source,
                                             includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                                             options: []) else {
            logs.append("コピー元を読めません：\(source.path)")
            return false
        }
        let sourcePrefix = source.standardizedFileURL.path + "/"
        for case let item as URL in enumerator {
            let itemPath = item.standardizedFileURL.path
            guard itemPath.hasPrefix(sourcePrefix) else { continue }
            let relative = String(itemPath.dropFirst(sourcePrefix.count))
            if !allowExcludedTopLevel && isExcludedRelativePath(relative) {
                skipped += 1
                continue
            }
            if allowExcludedTopLevel {
                // スナップショット往復でも .. と絶対パスだけは遮断する。
                let components = relative.split(separator: "/").map(String.init)
                if relative.hasPrefix("/") || components.contains("..") {
                    skipped += 1
                    continue
                }
            }
            let values = try? item.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            if values?.isSymbolicLink == true {
                skipped += 1
                continue
            }
            let dest = destination.appendingPathComponent(relative)
            if values?.isDirectory == true {
                try? fm.createDirectory(at: dest, withIntermediateDirectories: true)
                continue
            }
            if writeFile(from: item, to: dest, logs: &logs, quiet: quiet) {
                copied += 1
            } else {
                succeeded = false
            }
        }
        if !quiet {
            logs.append("マージ完了：\(copied)ファイル（除外 \(skipped)件）→ \(destination.path)")
        }
        return succeeded
    }

    @discardableResult
    private static func writeFile(from source: URL, to destination: URL,
                                  logs: inout [String], quiet: Bool = false) -> Bool {
        do {
            try fm.createDirectory(at: destination.deletingLastPathComponent(),
                                   withIntermediateDirectories: true)
            if fm.fileExists(atPath: destination.path) {
                let data = try Data(contentsOf: source)
                let result = writeFileAtomically(data, to: destination, allowEmpty: data.isEmpty)
                if !result.0 {
                    if !quiet {
                        logs.append("書き込み失敗：\(destination.path)（\(result.1)）")
                    }
                    return false
                }
            } else {
                try fm.copyItem(at: source, to: destination)
            }
            return true
        } catch {
            if !quiet {
                logs.append("コピー失敗：\(destination.path)（\(error.localizedDescription)）")
            }
            return false
        }
    }

    // MARK: 小物

    private static func extractArchive(_ archiveURL: URL, to destination: URL) throws {
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)
        let names = try ArchiveExtractor.listEntryPaths(atPath: archiveURL.path)
        for name in names {
            let components = name.split(separator: "/")
            if name.hasPrefix("/") || components.contains("..") {
                throw error("アーカイブに不正なパス（\(name)）が含まれているため中止しました。")
            }
        }
        let destPrefix = destination.standardizedFileURL.path + "/"
        try ArchiveExtractor.extractArchive(atPath: archiveURL.path) { entryPath, _, _ in
            var cleaned = entryPath
            while cleaned.hasPrefix("./") { cleaned = String(cleaned.dropFirst(2)) }
            if cleaned.isEmpty || cleaned == "." { return nil }
            let resolved = destination.appendingPathComponent(cleaned).standardizedFileURL
            guard resolved.path.hasPrefix(destPrefix) else { return nil }
            return resolved.path
        }
    }

    private static func findFile(named name: String, under root: URL) -> URL? {
        let direct = root.appendingPathComponent(name)
        if fm.fileExists(atPath: direct.path) { return direct }
        guard let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: nil) else {
            return nil
        }
        for case let item as URL in enumerator where item.lastPathComponent == name {
            return item
        }
        return nil
    }

    private static func readPlistDict(_ url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url),
              let obj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)
                as? [String: Any] else {
            return nil
        }
        return obj
    }

    private static func stringValue(_ value: Any?) -> String? {
        if let string = value as? String { return string }
        if let number = value as? NSNumber { return number.stringValue }
        return nil
    }

    private static func boolValue(_ value: Any?) -> Bool? {
        if let bool = value as? Bool { return bool }
        if let number = value as? NSNumber { return number.boolValue }
        if let string = value as? String {
            return ["true", "yes", "1"].contains(string.lowercased())
        }
        return nil
    }

    private static func dateText(_ value: Any?) -> String? {
        if let date = value as? Date {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .medium
            return formatter.string(from: date)
        }
        return stringValue(value)
    }

    private static func groupIDs(from value: Any?) -> [String] {
        if let strings = value as? [String] { return strings }
        if let dicts = value as? [[String: Any]] {
            return dicts.compactMap { stringValue($0["id"]) ?? stringValue($0["groupID"]) }
        }
        if let string = value as? String, !string.isEmpty { return [string] }
        return []
    }
}
