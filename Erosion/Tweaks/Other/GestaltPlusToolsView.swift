//
//  GestaltPlusToolsView.swift
//  Gestalt+ 2.0.0 集大成ツール
//  出典: Cardboard（容量・重複・ハッシュ・プロファイル・診断、GPL-3.0 仕様参照）
//        WQFiles（コンテナ容量・その場編集の補助、GPL-3.0 仕様参照）
//        M7C10（診断・App Group判定、GPL-3.0 仕様参照）
//        GestaltX（プロファイル差分・復旧導線、GPL-3.0 仕様参照）
//  コードは写さず自前実装。
//

import SwiftUI
import CryptoKit
import UniformTypeIdentifiers

struct GestaltPlusToolsView: View {
    var body: some View {
        List {
            Section("容量とファイル") {
                NavigationLink(destination: StorageAnalysisView()) {
                    Label("容量分析（大きいファイル・重複）", systemImage: "chart.pie")
                }
                NavigationLink(destination: HashToolView()) {
                    Label("ハッシュ計算（SHA-256／SHA-1／MD5）", systemImage: "number")
                }
            }
            Section("MobileGestalt") {
                NavigationLink(destination: TweakProfilesView()) {
                    Label("Tweakプロファイル（保存・切替・書き出し）", systemImage: "person.crop.rectangle.stack")
                }
            }
            Section("診断") {
                NavigationLink(destination: DiagnosticsPlusView()) {
                    Label("端末診断（容量・電池・温度・経路）", systemImage: "stethoscope")
                }
            }
            Section("外部カタログ") {
                NavigationLink(destination: PureKFDRepoView()) {
                    Label("PureKFD リポジトリ閲覧", systemImage: "shippingbox")
                }
            }
            Section("見た目") {
                NavigationLink(destination: AlternateIconView()) {
                    Label("アプリアイコン切替", systemImage: "app.badge")
                }
            }
            Section("利用不可の機能") {
                NavigationLink(destination: UnavailableFeaturesView()) {
                    Label("利用不可と理由の一覧", systemImage: "nosign")
                }
            }
        }
        .navigationTitle("集大成ツール")
    }
}

// MARK: - 容量分析

private struct FileEntry: Identifiable {
    let id = UUID()
    let url: URL
    let size: Int64
}

struct StorageAnalysisView: View {
    @State private var entries: [FileEntry] = []
    @State private var duplicates: [[FileEntry]] = []
    @State private var scanning = false
    @State private var status = "未走査"
    @State private var showFolderPicker = false

    var body: some View {
        List {
            Section {
                Button(scanning ? "走査中…" : "このアプリのデータを走査") { scan(roots: defaultRoots) }
                    .disabled(scanning)
                Button("フォルダを選んで走査") { showFolderPicker = true }
                    .disabled(scanning)
                Text(status).font(.caption).foregroundStyle(.secondary)
            } footer: {
                Text("読み取りのみ。削除はファイルブラウザ／キャッシュ掃除から行ってください。重複判定は同じサイズのファイル同士の SHA-256 比較です（50MB超は除外）。")
            }
            if !entries.isEmpty {
                Section("大きいファイル 上位50件") {
                    ForEach(entries.prefix(50)) { entry in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.url.lastPathComponent).font(.subheadline)
                            Text("\(ByteCountFormatter.string(fromByteCount: entry.size, countStyle: .file)) ・ \(entry.url.path)")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if !duplicates.isEmpty {
                Section("重複ファイル \(duplicates.count) 組") {
                    ForEach(Array(duplicates.enumerated()), id: \.offset) { _, group in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(group.count)件 ・ \(ByteCountFormatter.string(fromByteCount: group.first?.size ?? 0, countStyle: .file))")
                                .font(.subheadline)
                            ForEach(group) { entry in
                                Text(entry.url.path).font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("容量分析")
        .fileImporter(isPresented: $showFolderPicker, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result {
                let scoped = url.startAccessingSecurityScopedResource()
                scan(roots: [url]) { if scoped { url.stopAccessingSecurityScopedResource() } }
            }
        }
    }

    private var defaultRoots: [URL] {
        [URL.documentsDirectory,
         URL.libraryDirectory.appendingPathComponent("Caches"),
         URL.temporaryDirectory]
    }

    private func scan(roots: [URL], completion: (() -> Void)? = nil) {
        scanning = true
        status = "走査中…"
        Task.detached(priority: .userInitiated) {
            var found: [FileEntry] = []
            let fm = FileManager.default
            for root in roots {
                guard let enumerator = fm.enumerator(
                    at: root,
                    includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
                    options: [.skipsHiddenFiles]) else { continue }
                for case let url as URL in enumerator {
                    let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                    guard values?.isRegularFile == true, let size = values?.fileSize else { continue }
                    found.append(FileEntry(url: url, size: Int64(size)))
                    if found.count >= 20000 { break }
                }
            }
            let sorted = found.sorted { $0.size > $1.size }
            // 重複: 同サイズ・50MB以下をハッシュ比較
            var bySize: [Int64: [FileEntry]] = [:]
            for entry in sorted where entry.size > 0 && entry.size <= 50_000_000 {
                bySize[entry.size, default: []].append(entry)
            }
            var dupGroups: [[FileEntry]] = []
            for (_, group) in bySize where group.count > 1 {
                var byHash: [String: [FileEntry]] = [:]
                for entry in group {
                    if let data = try? Data(contentsOf: entry.url) {
                        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                        byHash[hash, default: []].append(entry)
                    }
                }
                for (_, same) in byHash where same.count > 1 { dupGroups.append(same) }
            }
            let total = sorted.reduce(Int64(0)) { $0 + $1.size }
            await MainActor.run {
                entries = sorted
                duplicates = dupGroups.sorted { ($0.first?.size ?? 0) > ($1.first?.size ?? 0) }
                status = "\(sorted.count)件 ・ 合計 \(ByteCountFormatter.string(fromByteCount: Int64(total), countStyle: .file))"
                scanning = false
                completion?()
            }
        }
    }
}

// MARK: - ハッシュ

struct HashToolView: View {
    @State private var showPicker = false
    @State private var result = ""
    @State private var fileName = ""

    var body: some View {
        List {
            Section {
                Button("ファイルを選ぶ") { showPicker = true }
                if !fileName.isEmpty { Text(fileName).font(.subheadline) }
            }
            if !result.isEmpty {
                Section("結果（タップでコピー）") {
                    ForEach(result.components(separatedBy: "\n"), id: \.self) { line in
                        Button(line) { UIPasteboard.general.string = line }
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.primary)
                    }
                }
            }
        }
        .navigationTitle("ハッシュ計算")
        .fileImporter(isPresented: $showPicker, allowedContentTypes: [.item]) { outcome in
            guard case .success(let url) = outcome else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            fileName = url.lastPathComponent
            guard let data = try? Data(contentsOf: url) else {
                result = "読み取り失敗"
                return
            }
            let sha256 = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            let sha1 = Insecure.SHA1.hash(data: data).map { String(format: "%02x", $0) }.joined()
            let md5 = Insecure.MD5.hash(data: data).map { String(format: "%02x", $0) }.joined()
            result = "SHA-256: \(sha256)\nSHA-1: \(sha1)\nMD5: \(md5)\nサイズ: \(data.count) バイト"
        }
    }
}

// MARK: - Tweakプロファイル

struct TweakProfilesView: View {
    @State private var profiles: [URL] = []
    @State private var newName = ""
    @State private var status = ""
    @State private var pendingApply: URL?
    @State private var diffText = ""

    private var profileDir: URL {
        let dir = URL.documentsDirectory.appendingPathComponent("GestaltProfiles", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("プロファイル名", text: $newName)
                    Button("現在の状態を保存") { saveCurrent() }
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if !status.isEmpty {
                    Text(status).font(.caption).foregroundStyle(.secondary)
                }
            } footer: {
                Text("現在の MobileGestalt.plist を名前付きで保存します。適用時は差分を確認してから、変更前スナップショット＋読回検証＋自動ロールバック付きで書き込みます。純正バックアップ（OriginalGestalt.plist）には触れません。")
            }
            Section("保存済みプロファイル") {
                if profiles.isEmpty {
                    Text("まだありません").foregroundStyle(.secondary)
                }
                ForEach(profiles, id: \.path) { url in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(url.deletingPathExtension().lastPathComponent)
                            Text(fileInfo(url)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }
                        Button("適用") { prepareApply(url) }
                            .buttonStyle(.bordered)
                    }
                }
                .onDelete { offsets in
                    for index in offsets { try? FileManager.default.removeItem(at: profiles[index]) }
                    reload()
                }
            }
        }
        .navigationTitle("Tweakプロファイル")
        .onAppear { reload() }
        .alert("プロファイルを適用しますか？", isPresented: Binding(
            get: { pendingApply != nil },
            set: { if !$0 { pendingApply = nil } })) {
            Button("キャンセル", role: .cancel) { pendingApply = nil }
            Button("適用する", role: .destructive) {
                if let url = pendingApply { apply(url) }
                pendingApply = nil
            }
        } message: {
            Text(diffText)
        }
    }

    private func fileInfo(_ url: URL) -> String {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        let date = attrs?[.modificationDate] as? Date
        let dateText = date.map { DateFormatter.localizedString(from: $0, dateStyle: .short, timeStyle: .short) } ?? ""
        return "\(ByteCountFormatter.string(fromByteCount: size, countStyle: .file)) ・ \(dateText)"
    }

    private func reload() {
        profiles = ((try? FileManager.default.contentsOfDirectory(
            at: profileDir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "plist" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func grantThen(_ work: @escaping () -> Void) {
        Task {
            _ = await wq.grantAccessAsync(path: MGURL.fsGestaltURL.deletingLastPathComponent().path)
            await MainActor.run { work() }
        }
    }

    private func saveCurrent() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        grantThen {
            guard let data = try? Data(contentsOf: MGURL.fsGestaltURL), !data.isEmpty else {
                status = "現在の MobileGestalt を読めませんでした（App Group／署名を確認）"
                return
            }
            let dest = profileDir.appendingPathComponent("\(name).plist")
            do {
                try data.write(to: dest, options: .atomic)
                status = "「\(name)」を保存しました（\(data.count) バイト）"
                newName = ""
                reload()
            } catch {
                status = "保存失敗: \(error.localizedDescription)"
            }
        }
    }

    private func prepareApply(_ url: URL) {
        grantThen {
            guard let profileData = try? Data(contentsOf: url),
                  let liveData = try? Data(contentsOf: MGURL.fsGestaltURL),
                  let profileDict = try? PropertyListSerialization.propertyList(from: profileData, options: [], format: nil) as? NSDictionary,
                  let liveDict = try? PropertyListSerialization.propertyList(from: liveData, options: [], format: nil) as? NSDictionary else {
                status = "プロファイルまたは現在の MobileGestalt を読めませんでした"
                return
            }
            let diff = mgComputeDiff(from: liveDict, to: profileDict)
            if diff.isEmpty {
                diffText = "現在の状態と差分はありません。"
            } else {
                let lines = diff.prefix(20).map { "・\($0.label): \($0.beforeText) → \($0.afterText)" }
                diffText = "変更 \(diff.count) 件:\n" + lines.joined(separator: "\n")
                    + (diff.count > 20 ? "\n…ほか \(diff.count - 20) 件" : "")
                    + "\n\n地域・機種まわりが含まれる場合、日本版では Siri AI が劣化する実例があります。"
            }
            pendingApply = url
        }
    }

    private func apply(_ url: URL) {
        grantThen {
            guard let data = try? Data(contentsOf: url),
                  let profileDict = (try? PropertyListSerialization.propertyList(
                    from: data, options: [], format: nil)) as? NSDictionary,
                  let liveData = try? Data(contentsOf: MGURL.fsGestaltURL),
                  let liveDict = (try? PropertyListSerialization.propertyList(
                    from: liveData, options: [], format: nil)) as? NSDictionary else {
                status = "プロファイルを読めませんでした"
                return
            }
            // 永続化（2.1.1）: 全体上書きでなく、プロファイルの CacheExtra を
            // 現在の実機状態へマージする（CacheData は実機側を維持）。
            DesiredStateStore.save(candidate: profileDict)
            guard let merged = DesiredStateStore.mergedCandidate(live: liveDict),
                  let mergedData = try? PropertyListSerialization.data(
                    fromPropertyList: merged, format: .binary, options: 0) else {
                status = "マージ候補を作れませんでした"
                return
            }
            let result = mgWriteDetailed(mergedData)
            status = result.0
                ? "適用しました。再スプリングまたは再起動で反映されます。"
                : "適用失敗: \(result.1)"
        }
    }
}

// MARK: - 端末診断

struct DiagnosticsPlusView: View {
    @State private var diskText = "—"
    @State private var batteryText = "—"

    var body: some View {
        List {
            Section("端末") {
                row("機種", machineName())
                row("OS", "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)（\(buildNumber())）")
                row("アクセス経路", isSplorkRouteActive() ? "Splork（hotd0g）" : "worse_query")
                row("App Group", group.isEmpty ? "なし（署名で剥がれた可能性）" : group)
                row("LiveContainer", isRunningInLiveContainer() ? "実行中" : "通常インストール")
            }
            Section("状態") {
                row("空き容量", diskText)
                row("バッテリー", batteryText)
                row("温度状態", thermalText)
            }
            Section {
                Text("App Group が「なし」の場合、worse_query は成立しません。KSign＋khoindvn では「証明書 Bundle ID を使う」設定で署名し直すか、AppNextStore 署名を使ってください。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("端末診断")
        .onAppear { refresh() }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
        }
    }

    private var thermalText: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return "通常"
        case .fair: return "やや高温"
        case .serious: return "高温"
        case .critical: return "危険な高温"
        @unknown default: return "不明"
        }
    }

    private func refresh() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let level = UIDevice.current.batteryLevel
        let state: String
        switch UIDevice.current.batteryState {
        case .charging: state = "充電中"
        case .full: state = "満充電"
        case .unplugged: state = "放電中"
        default: state = "不明"
        }
        batteryText = level >= 0 ? "\(Int(level * 100))%（\(state)）" : state
        if let values = try? URL.documentsDirectory.resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]),
           let available = values.volumeAvailableCapacityForImportantUsage,
           let total = values.volumeTotalCapacity {
            diskText = "\(ByteCountFormatter.string(fromByteCount: available, countStyle: .file)) / \(ByteCountFormatter.string(fromByteCount: Int64(total), countStyle: .file))"
        }
    }
}

// MARK: - PureKFD リポジトリ閲覧

struct PureKFDRepoView: View {
    @State private var repoURLText = ""
    @State private var packages: [(name: String, detail: String)] = []
    @State private var status = "リポジトリJSONのURLを入力してください"
    @State private var loading = false
    @AppStorage("purekfdRepoURL") private var savedURL = ""

    var body: some View {
        List {
            Section {
                TextField("https://…/repo.json", text: $repoURLText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button(loading ? "取得中…" : "取得") { fetch() }
                    .disabled(loading || repoURLText.isEmpty)
                Text(status).font(.caption).foregroundStyle(.secondary)
            } footer: {
                Text("閲覧専用です。PureKFD の tweak は旧iOS／SparseRestore前提の操作が多く、iPadOS 27.3 Beta 1 でそのまま実行できるものは限られます。実行はせず、内容確認だけを行います（効かないものを効くふりはしません）。")
            }
            if !packages.isEmpty {
                Section("パッケージ \(packages.count) 件") {
                    ForEach(Array(packages.enumerated()), id: \.offset) { _, pkg in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pkg.name).font(.subheadline)
                            if !pkg.detail.isEmpty {
                                Text(pkg.detail).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("PureKFD リポジトリ")
        .onAppear { if repoURLText.isEmpty { repoURLText = savedURL } }
    }

    private func fetch() {
        guard let url = URL(string: repoURLText.trimmingCharacters(in: .whitespaces)),
              url.scheme == "https" || url.scheme == "http" else {
            status = "URLが不正です"
            return
        }
        loading = true
        savedURL = repoURLText
        Task {
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                let parsed = Self.parsePackages(data)
                await MainActor.run {
                    packages = parsed
                    status = parsed.isEmpty ? "パッケージ一覧を読み取れませんでした" : "\(parsed.count) 件を読み取りました"
                    loading = false
                }
            } catch {
                await MainActor.run {
                    status = "取得失敗: \(error.localizedDescription)"
                    loading = false
                }
            }
        }
    }

    private static func parsePackages(_ data: Data) -> [(name: String, detail: String)] {
        guard let object = try? JSONSerialization.jsonObject(with: data) else { return [] }
        var items: [[String: Any]] = []
        if let dict = object as? [String: Any] {
            for key in ["packages", "tweaks", "items", "repo"] {
                if let array = dict[key] as? [[String: Any]] { items = array; break }
            }
            if items.isEmpty, dict["name"] != nil { items = [dict] }
        } else if let array = object as? [[String: Any]] {
            items = array
        }
        return items.map { item in
            let name = (item["name"] as? String) ?? (item["title"] as? String) ?? "（名前なし）"
            let author = (item["author"] as? String) ?? ""
            let desc = (item["description"] as? String) ?? (item["desc"] as? String) ?? ""
            let version = (item["version"] as? String) ?? ""
            let detail = [author, version, desc].filter { !$0.isEmpty }.joined(separator: " ・ ")
            return (name, detail)
        }
    }
}

// MARK: - 代替アイコン

struct AlternateIconView: View {
    @State private var status = ""

    private let icons: [(name: String?, label: String)] = [
        (nil, "標準（青〜紫）"),
        ("AppIconDark", "ダーク"),
        ("AppIconPurple", "パープル"),
    ]

    var body: some View {
        List {
            Section {
                ForEach(icons, id: \.label) { icon in
                    Button(icon.label) { setIcon(icon.name) }
                }
                if !status.isEmpty {
                    Text(status).font(.caption).foregroundStyle(.secondary)
                }
            } footer: {
                Text("署名方法によっては代替アイコンが使えない場合があります。その場合は理由を表示します。")
            }
        }
        .navigationTitle("アプリアイコン切替")
    }

    private func setIcon(_ name: String?) {
        guard UIApplication.shared.supportsAlternateIcons else {
            status = "この署名では代替アイコンに対応していません"
            return
        }
        UIApplication.shared.setAlternateIconName(name) { error in
            status = error.map { "切替失敗: \($0.localizedDescription)" } ?? "切り替えました"
        }
    }
}

// MARK: - 利用不可一覧

struct UnavailableFeaturesView: View {
    private let items: [(String, String, String)] = [
        ("カスタム解像度", "Cardboard",
         "表示系の書き換えは bootloop・表示崩れの危険が高く、iPad Pro M5 の純正解像度で実益がないため実装しません。"),
        ("PureKFD tweak の実行", "Cardboard",
         "操作の多くが旧iOS／SparseRestore前提で 27.3 Beta 1 では効きません。リポジトリ閲覧のみ提供します。"),
        ("通話録音トーン無効化", "Regitela",
         "iPad は通話録音の対象外のため実効がありません。"),
        ("ダイヤラーテーマの実効", "Erosion／Terrain／Cardboard",
         "iPad に電話キーパッドがないため、画面は残しますが実効はありません。"),
        ("触覚フィードバック", "Cardboard",
         "iPad には Taptic Engine がないため効きません。"),
        ("partial restore 系（Nugget配送）", "Nugget",
         "iOS 27 でデータ損失警告があるため一切使いません。"),
        ("デーモン無効化", "Nugget",
         "root所有の disabled.plist が必要で到達範囲外です。"),
        ("EU Enabler／Feature Flags", "Nugget",
         "/var/db 配下が必要で到達範囲外です。日本版ガードにも抵触します。"),
        ("AirLift 本体（ペアリング常駐）", "M7C10",
         "RemotePairing常駐は AppNext 側の役割のため、Gestalt+ では実装しません。ペアリング互換テンプレートは提供済みです。"),
    ]

    var body: some View {
        List {
            Section {
                Text("集大成の対象ツールのうち、iPad Pro M5／iPadOS 27.3 Beta 1 で実装できない・実効がないものは、できるふりをせず理由付きでここにまとめます。")
                    .font(.subheadline)
            }
            ForEach(items, id: \.0) { item in
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.2).font(.subheadline)
                    }
                } header: {
                    Text("\(item.0)（\(item.1)）")
                }
            }
        }
        .navigationTitle("利用不可と理由")
    }
}
