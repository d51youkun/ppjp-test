//
//  ContainerTemplateView.swift
//  Erosion
//
//  Nugget のテンプレート（カスタム操作・ファイル編集）に相当する
//  コンテナ範囲内テンプレート機構の自前実装（1.1.0）。
//  Nugget のコードや同梱素材は使わず、到達可能な plist に対する
//  「設定／削除」操作だけを、プレビュー・バックアップ・ロールバック
//  つきで実行する。partial restore 形式のテンプレートは受け付けない。
//

import SwiftUI
import CryptoKit
import UniformTypeIdentifiers

private enum TemplateTarget: String, CaseIterable, Identifiable {
    case globalPreferences
    case nanoRegistry
    case springBoard

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .globalPreferences: return "全体設定（.GlobalPreferences）"
        case .nanoRegistry: return "Watch 互換（NanoRegistry）"
        case .springBoard: return "SpringBoard 設定"
        }
    }

    var filePath: String {
        switch self {
        case .globalPreferences:
            return "/private/var/mobile/Library/Preferences/.GlobalPreferences.plist"
        case .nanoRegistry:
            return "/private/var/mobile/Library/Preferences/com.apple.NanoRegistry.plist"
        case .springBoard:
            return "/private/var/mobile/Library/Preferences/com.apple.springboard.plist"
        }
    }

    var backupName: String {
        switch self {
        case .globalPreferences: return "OriginalGlobalPreferences.plist"
        case .nanoRegistry: return "OriginalNanoRegistry.plist"
        case .springBoard: return "OriginalSpringBoardPreferences.plist"
        }
    }
}

private struct PlistTemplate: Identifiable {
    let id = UUID()
    let name: String
    let detail: String
    let target: TemplateTarget
    let setValues: [String: Any]
    let removeKeys: [String]
}

struct ContainerTemplateView: View {
    @EnvironmentObject private var mgr: ErosionManager

    @State private var pendingTemplate: PlistTemplate? = nil
    @State private var diffLines: [String] = []
    @State private var showImporter = false
    @State private var isBusy = false

    private static let presets: [PlistTemplate] = [
        PlistTemplate(
            name: "Liquid Glass 最小化",
            detail: "屈折・高光・Dock／時計／ボタンのガラス材質を止め、描画負荷を下げます",
            target: .globalPreferences,
            setValues: [
                "SBDisableSpecularEverywhereUsingLSSAssertion": true,
                "SolariumDisableOuterRefraction": true,
                "SolariumAllowHDR": false,
                "SBDisableGlassDock": true,
                "SBDisallowGlassTime": true,
                "SBDisallowGlassButtons": true,
                "com.apple.SwiftUI.DisableSolarium": true
            ],
            removeKeys: []
        ),
        PlistTemplate(
            name: "Metal HUD 有効化",
            detail: "側載／TestFlight の Metal アプリに FPS と GPU メモリ表示を出します",
            target: .globalPreferences,
            setValues: ["MetalForceHudEnabled": true],
            removeKeys: []
        ),
        PlistTemplate(
            name: "アニメーション最小化",
            detail: "アイコン飛入・壁紙パララックス・時計アイコン秒針を止めます",
            target: .globalPreferences,
            setValues: [
                "SBDisableIconFlyInAnimation": true,
                "SBDisableParallax": true,
                "SBDisableClockIconSecondsHand": true
            ],
            removeKeys: []
        ),
        PlistTemplate(
            name: "ステータスバー簡素化",
            detail: "戻る先の表示と低バッテリー警告を止めます",
            target: .globalPreferences,
            setValues: [
                "SBNeverBreadcrumb": true,
                "SBHideLowPowerAlerts": true
            ],
            removeKeys: []
        ),
        PlistTemplate(
            name: "Watch 互換バージョン緩和",
            detail: "ペアリング互換バージョンの上限を緩めます。個人識別子は書き込みません",
            target: .nanoRegistry,
            setValues: [
                "maxPairingCompatibilityVersion": 37,
                "minPairingCompatibilityVersion": 1,
                "minPairingCompatibilityVersionWithChipID": 1,
                "IOS_PAIRING_EOL_MIN_PAIRING_COMPATIBILITY_VERSION_CHIPIDS": ""
            ],
            removeKeys: []
        ),
        PlistTemplate(
            name: "SpringBoard 充電中減光の無効化",
            detail: "充電中に画面が暗くなる／ロックする動作を止める設定を試します。効かない場合は Managed Preferences 専用の可能性があります",
            target: .springBoard,
            setValues: ["SBDontDimOrLockOnAC": true],
            removeKeys: []
        )
    ]

    var body: some View {
        List {
            Section {
                ForEach(Self.presets) { preset in
                    Button {
                        Task { await prepare(preset) }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(preset.name)
                                .foregroundStyle(.primary)
                            Text("\(preset.target.displayName)・\(preset.detail)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .disabled(isBusy)
                }
            } header: {
                HeaderLabel("プリセット", symbol: "square.grid.2x2")
            } footer: {
                Text("押すと差分プレビューを表示します。確認するまで書き込みません。初回バックアップは上書きせず、変更前スナップショットも保存します。")
            }

            Section {
                Button {
                    showImporter = true
                } label: {
                    Label("JSON テンプレートを取り込む", systemImage: "square.and.arrow.down")
                }
                .disabled(isBusy)
                Text("形式：{\"名前\":\"…\",\"対象\":\"全体設定\",\"設定\":{\"キー\":true},\"削除\":[\"キー\"]}。対象は「全体設定」「Watch互換」「SpringBoard」のいずれかです。値は真偽・数値・文字列だけを受け付けます。到達範囲外のパスを指定するテンプレートは受け付けません。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                HeaderLabel("カスタムテンプレート", symbol: "doc.badge.plus")
            }

            Section {
                Button(role: .destructive) {
                    confirmClearScreenTime()
                } label: {
                    Label("ScreenTimeAgent 設定を消去", systemImage: "timer")
                }
                .disabled(isBusy)
                Text("ScreenTimeAgent.plist を空にします。デーモン無効化そのものは /var/db 配下が必要なため利用不可で、これは到達可能な設定ファイルの消去だけです。変更前バックアップを保存します。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                HeaderLabel("その他のコンテナ操作", symbol: "wrench.and.screwdriver")
            }

            Section {
                ForEach(TemplateTarget.allCases) { target in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(target.displayName)
                            Text(backupExists(target) ? "初回バックアップ保存済み" : "初回バックアップ未保存")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if backupExists(target) {
                            Button("復元") {
                                Task { await restoreBackup(target) }
                            }
                            .disabled(isBusy)
                        }
                    }
                }
            } header: {
                HeaderLabel("初回バックアップ", symbol: "arrow.counterclockwise")
            }
        }
        .navigationTitle("テンプレート")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json, .plainText], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                Task { await importTemplate(from: url) }
            case .failure(let err):
                Alertinator.shared.alert(title: "ファイルを選べませんでした", body: err.localizedDescription)
            }
        }
        .sheet(item: $pendingTemplate) { template in
            NavigationStack {
                List(diffLines, id: \.self) { line in
                    Text(line)
                        .font(.system(.caption, design: .monospaced))
                }
                .navigationTitle(template.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("キャンセル") { pendingTemplate = nil }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("確認して適用") {
                            let target = template
                            pendingTemplate = nil
                            Task { await apply(target) }
                        }
                        .fontWeight(.semibold)
                    }
                }
            }
        }
    }

    // MARK: - バックアップ

    private func backupURL(_ target: TemplateTarget) -> URL {
        URL.documentsDirectory.appendingPathComponent(target.backupName)
    }

    private func backupExists(_ target: TemplateTarget) -> Bool {
        fm.fileExists(atPath: backupURL(target).path)
    }

    private func ensureFirstBackup(_ target: TemplateTarget, currentData: Data) {
        let url = backupURL(target)
        guard !fm.fileExists(atPath: url.path) else { return }
        try? currentData.write(to: url, options: .atomic)
        mgExcludeFromCloudBackup(url)
        let sha = SHA256.hash(data: currentData).map { String(format: "%02x", $0) }.joined()
        let shaURL = url.appendingPathExtension("sha256")
        try? Data(sha.utf8).write(to: shaURL, options: .atomic)
        mgExcludeFromCloudBackup(shaURL)
    }

    // MARK: - 読み込み・プレビュー・適用

    private func loadTarget(_ target: TemplateTarget) async -> (dict: NSMutableDictionary, data: Data)? {
        let dir = (target.filePath as NSString).deletingLastPathComponent
        _ = await wq.grantAccessAsync(path: dir, requireWrite: true)
        if fm.fileExists(atPath: target.filePath), !fm.isWritableFile(atPath: target.filePath) {
            _ = await wq.grantAccessAsync(path: target.filePath, requireWrite: true)
        }
        guard fm.isReadableFile(atPath: target.filePath),
              let data = try? Data(contentsOf: URL(fileURLWithPath: target.filePath)),
              let dict = (try? PropertyListSerialization.propertyList(from: data, options: [.mutableContainersAndLeaves], format: nil)) as? NSMutableDictionary else {
            return nil
        }
        return (dict, data)
    }

    private func formatValue(_ value: Any?) -> String {
        guard let value else { return "（なし）" }
        if let b = value as? Bool { return b ? "true" : "false" }
        return "\(value)"
    }

    private func prepare(_ template: PlistTemplate) async {
        isBusy = true
        defer { isBusy = false }
        guard let loaded = await loadTarget(template.target) else {
            Alertinator.shared.alert(
                title: "対象ファイルへ到達できません",
                body: "\(template.target.displayName)（\(template.target.filePath)）を読み込めませんでした。署名の App Group を確認してください。到達できない場合は書き込みません。"
            )
            return
        }
        ensureFirstBackup(template.target, currentData: loaded.data)
        var lines: [String] = ["対象：\(template.target.displayName)"]
        for key in template.setValues.keys.sorted() {
            lines.append("\(key)：\(formatValue(loaded.dict[key])) → \(formatValue(template.setValues[key]))")
        }
        for key in template.removeKeys.sorted() {
            lines.append("\(key)：\(formatValue(loaded.dict[key])) → （削除）")
        }
        diffLines = lines
        pendingTemplate = template
    }

    private func apply(_ template: PlistTemplate) async {
        isBusy = true
        defer { isBusy = false }
        guard let loaded = await loadTarget(template.target) else {
            Alertinator.shared.alert(title: "対象ファイルへ到達できません", body: "適用前に読み込めなくなったため中止しました。")
            return
        }
        ensureFirstBackup(template.target, currentData: loaded.data)

        let candidate = loaded.dict
        for (key, value) in template.setValues {
            if let b = value as? Bool {
                candidate[key] = b ? kCFBooleanTrue : kCFBooleanFalse
            } else {
                candidate[key] = value
            }
        }
        for key in template.removeKeys {
            candidate.removeObject(forKey: key)
        }

        do {
            let binaryData = try PropertyListSerialization.data(fromPropertyList: candidate, format: .binary, options: 0)
            guard binaryData.count > 48,
                  (try? PropertyListSerialization.propertyList(from: binaryData, options: [], format: nil)) is NSDictionary else {
                throw NSError(domain: "Erosion.Template", code: 1, userInfo: [NSLocalizedDescriptionKey: "生成した設定ファイルの検証に失敗したため中止しました"])
            }
            // 変更前スナップショット
            let preURL = URL.documentsDirectory.appendingPathComponent("PreApply-\(template.target.backupName)")
            try? loaded.data.write(to: preURL, options: .atomic)
            mgExcludeFromCloudBackup(preURL)

            let targetURL = URL(fileURLWithPath: template.target.filePath)
            let res = writeFileAtomically(binaryData, to: targetURL, createIfMissing: true)
            guard res.0 else {
                throw NSError(domain: "Erosion.Template", code: 2, userInfo: [NSLocalizedDescriptionKey: res.1])
            }
            let readback = try Data(contentsOf: targetURL)
            guard readback == binaryData else {
                _ = writeFileAtomically(loaded.data, to: targetURL, createIfMissing: true)
                throw NSError(domain: "Erosion.Template", code: 3, userInfo: [NSLocalizedDescriptionKey: "読回検証に失敗したため、変更前の状態へ自動ロールバックしました"])
            }
            Haptic.shared.notify(.success)
            Alertinator.shared.alert(
                title: "テンプレートを適用しました",
                body: "「\(template.name)」を \(template.target.displayName) へ書き込み、読回検証まで完了しました。反映には Respring が必要な場合があります。",
                actionLabel: "今すぐ Respring",
                action: { mgr.shouldRespring = true }
            )
        } catch {
            Haptic.shared.notify(.error)
            Alertinator.shared.alert(title: "テンプレートの適用に失敗しました", body: error.localizedDescription)
        }
    }

    private func restoreBackup(_ target: TemplateTarget) async {
        isBusy = true
        defer { isBusy = false }
        let url = backupURL(target)
        guard let bakData = try? Data(contentsOf: url),
              (try? PropertyListSerialization.propertyList(from: bakData, options: [], format: nil)) is NSDictionary else {
            Alertinator.shared.alert(title: "バックアップを読み込めません", body: "\(target.displayName) の初回バックアップが見つからないか、壊れています。")
            return
        }
        let shaURL = url.appendingPathExtension("sha256")
        if let shaData = try? Data(contentsOf: shaURL),
           let savedHex = String(data: shaData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           savedHex.count == 64 {
            let actualHex = SHA256.hash(data: bakData).map { String(format: "%02x", $0) }.joined()
            guard actualHex.caseInsensitiveCompare(savedHex) == .orderedSame else {
                Alertinator.shared.alert(title: "バックアップの検証に失敗しました", body: "SHA-256 が一致しないため、復元を中止しました。")
                return
            }
        }
        guard let loaded = await loadTarget(target) else {
            Alertinator.shared.alert(title: "対象ファイルへ到達できません", body: "復元先へ書き込めないため中止しました。")
            return
        }
        let preURL = URL.documentsDirectory.appendingPathComponent("PreApply-\(target.backupName)")
        try? loaded.data.write(to: preURL, options: .atomic)
        mgExcludeFromCloudBackup(preURL)
        let targetURL = URL(fileURLWithPath: target.filePath)
        let res = writeFileAtomically(bakData, to: targetURL, createIfMissing: true)
        if res.0, (try? Data(contentsOf: targetURL)) == bakData {
            Haptic.shared.notify(.success)
            Alertinator.shared.alert(
                title: "初回バックアップへ復元しました",
                body: "\(target.displayName) を初めて変更する前の状態へ戻しました。反映には Respring が必要な場合があります。",
                actionLabel: "今すぐ Respring",
                action: { mgr.shouldRespring = true }
            )
        } else {
            _ = writeFileAtomically(loaded.data, to: targetURL, createIfMissing: true)
            Alertinator.shared.alert(title: "復元に失敗したため戻しました", body: res.1)
        }
    }

    // MARK: - JSON 取り込み

    private func importTemplate(from url: URL) async {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            Alertinator.shared.alert(title: "テンプレートを読み込めません", body: "JSON 形式ではありません。")
            return
        }
        let name = (obj["名前"] as? String) ?? (obj["name"] as? String) ?? "取り込んだテンプレート"
        let targetName = (obj["対象"] as? String) ?? (obj["target"] as? String) ?? ""
        let target: TemplateTarget?
        switch targetName {
        case "全体設定", "globalPreferences", ".GlobalPreferences":
            target = .globalPreferences
        case "Watch互換", "Watch 互換", "nanoRegistry", "NanoRegistry":
            target = .nanoRegistry
        case "SpringBoard", "springBoard":
            target = .springBoard
        default:
            target = nil
        }
        guard let target else {
            Alertinator.shared.alert(
                title: "対象が不正です",
                body: "対象は「全体設定」「Watch互換」「SpringBoard」のいずれかにしてください。到達範囲外のパスを指定するテンプレートは受け付けません。"
            )
            return
        }
        let rawSet = (obj["設定"] as? [String: Any]) ?? (obj["set"] as? [String: Any]) ?? [:]
        var setValues: [String: Any] = [:]
        for (key, value) in rawSet {
            if value is Bool || value is NSNumber || value is String {
                setValues[key] = value
            } else {
                Alertinator.shared.alert(title: "値が不正です", body: "キー「\(key)」の値は真偽・数値・文字列だけを受け付けます。")
                return
            }
        }
        let removeKeys = ((obj["削除"] as? [String]) ?? (obj["remove"] as? [String]) ?? [])
        guard !setValues.isEmpty || !removeKeys.isEmpty else {
            Alertinator.shared.alert(title: "操作が空です", body: "「設定」か「削除」のどちらかが必要です。")
            return
        }
        let template = PlistTemplate(
            name: name,
            detail: "取り込んだ JSON テンプレート",
            target: target,
            setValues: setValues,
            removeKeys: removeKeys
        )
        await prepare(template)
    }

    // MARK: - ScreenTime

    private func confirmClearScreenTime() {
        Alertinator.shared.alert(
            title: "ScreenTimeAgent 設定を消去しますか？",
            body: "ScreenTimeAgent.plist を空にします。変更前バックアップを保存し、失敗した場合は戻します。デーモン無効化そのものではありません。",
            actionLabel: "消去する",
            action: {
                Task { await clearScreenTime() }
            }
        )
    }

    private func clearScreenTime() async {
        isBusy = true
        defer { isBusy = false }
        let path = "/private/var/mobile/Library/Preferences/ScreenTimeAgent.plist"
        let dir = (path as NSString).deletingLastPathComponent
        _ = await wq.grantAccessAsync(path: dir, requireWrite: true)
        if fm.fileExists(atPath: path), !fm.isWritableFile(atPath: path) {
            _ = await wq.grantAccessAsync(path: path, requireWrite: true)
        }
        guard fm.fileExists(atPath: path) else {
            Alertinator.shared.alert(title: "対象がありません", body: "ScreenTimeAgent.plist が見つかりませんでした。既に消去済みの可能性があります。")
            return
        }
        guard let previous = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            Alertinator.shared.alert(title: "対象へ到達できません", body: "ScreenTimeAgent.plist を読み込めませんでした。署名の App Group を確認してください。")
            return
        }
        let backup = URL.documentsDirectory.appendingPathComponent("OriginalScreenTimeAgent.plist")
        if !fm.fileExists(atPath: backup.path) {
            try? previous.write(to: backup, options: .atomic)
            mgExcludeFromCloudBackup(backup)
        }
        let targetURL = URL(fileURLWithPath: path)
        let res = writeFileAtomically(Data(), to: targetURL, allowEmpty: true)
        if res.0, ((try? Data(contentsOf: targetURL))?.isEmpty ?? false) {
            Haptic.shared.notify(.success)
            Alertinator.shared.alert(
                title: "ScreenTimeAgent 設定を消去しました",
                body: "反映には再起動が必要な場合があります。戻す場合は任意ファイル置換でバックアップを書き戻してください。",
                actionLabel: "今すぐ Respring",
                action: { mgr.shouldRespring = true }
            )
        } else {
            _ = writeFileAtomically(previous, to: targetURL)
            Alertinator.shared.alert(title: "消去に失敗したため戻しました", body: res.1)
        }
    }
}
