//
//  GestaltPlusHomeView.swift
//  Gestalt+ 2.0.0 — iPad向けホーム（ダッシュボード＋機能検索＋カテゴリ）
//

import SwiftUI
import UIKit

enum GestaltPlusDestination: String, CaseIterable, Identifiable {
    case gestalt, catalog, statusBar, posterBoard, lockQuickActions, wallpaperCatalog, keypad
    case ringtones, liquidGlass, appBackup, cacheCleaner, adBlocker
    case containerTemplate, config, operations, worseQuery, files
    case aiDiag, power, crash, appGroup, voiceMemos, tools, credits, log, launchAudio

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gestalt: return "MobileGestalt 編集"
        case .catalog: return "Misaka26／Nugget 機能カタログ"
        case .statusBar: return "ステータスバー編集"
        case .posterBoard: return "ロック画面壁紙（.tendies）"
        case .lockQuickActions: return "ロック画面の両端ボタン"
        case .wallpaperCatalog: return "オンライン壁紙カタログ"
        case .keypad: return "ダイヤラー美化"
        case .ringtones: return "着信音とホーム画面レイアウト"
        case .liquidGlass: return "Liquid Glass と Metal HUD"
        case .appBackup: return "アプリデータのバックアップ／復元"
        case .cacheCleaner: return "キャッシュ掃除"
        case .adBlocker: return "起動広告キャッシュの固定"
        case .containerTemplate: return "コンテナ系テンプレート"
        case .config: return "システム設定と監視モード"
        case .operations: return "任意ファイル置換"
        case .worseQuery: return "worse_query 生ツール"
        case .files: return "ファイルブラウザ"
        case .aiDiag: return "Apple Intelligence 診断"
        case .power: return "バッテリーと温度"
        case .crash: return "クラッシュ／Jetsam ログ"
        case .appGroup: return "App Group ハブ"
        case .voiceMemos: return "ボイスメモと AI モデル確認"
        case .tools: return "集大成ツール（容量・ハッシュ・プロファイル等）"
        case .credits: return "出典とライセンス"
        case .log: return "実行ログ"
        case .launchAudio: return "起動画像とアプリ音"
        }
    }

    var subtitle: String {
        switch self {
        case .gestalt: return "プリセット・キー編集・差分プレビュー・復元"
        case .catalog: return "地域15か国・機種偽装・CarPlay等（危険項目は解錠制）"
        case .statusBar: return "キャリア名・時刻・電波表示などの上書き"
        case .posterBoard: return "PosterBoard 壁紙の適用とリセット"
        case .lockQuickActions: return "iPhone風に下部両端へ懐中電灯／カメラ等（iPad表示は未確認）"
        case .wallpaperCatalog: return "Terrain系カタログから .tendies を取得"
        case .keypad: return "電話キーパッドのテーマ（iPadでは実効なし）"
        case .ringtones: return "純正着信音への直接書き込みと配置スナップショット"
        case .liquidGlass: return "描画まわりの全体設定とフレームレート表示"
        case .appBackup: return "IconTweak／Apps Manager形式の復元も対応"
        case .cacheCleaner: return "コンテナ内キャッシュの走査と削除"
        case .adBlocker: return "広告キャッシュを読み取り専用に固定"
        case .containerTemplate: return "到達可能な plist へのテンプレート適用"
        case .config: return "ロック画面文字・銘牌・監視モード（危険）"
        case .operations: return "到達範囲内のファイル置換"
        case .worseQuery: return "認可の取得・保持・解放とフォルダ一覧"
        case .files: return "コンテナ横断ブラウザ、plist／16進／SQLite／Mach-O"
        case .aiDiag: return "地域・資格まわりの読み取り診断"
        case .power: return "電池・温度・電力の統計"
        case .crash: return "診断ログの閲覧"
        case .appGroup: return "共有グループの分流ルール書き出し"
        case .voiceMemos: return "録音の取り出しとモデル状態"
        case .tools: return "容量分析・重複検出・PureKFD閲覧・診断ほか"
        case .credits: return "取り込んだ全ツールの出典表記"
        case .log: return "起動時と各操作のログ"
        case .launchAudio: return "アプリの起動画像・通知音を差し替え（原本バックアップ付き）"
        }
    }

    var symbol: String {
        switch self {
        case .gestalt: return "slider.horizontal.3"
        case .catalog: return "square.grid.2x2"
        case .statusBar: return "antenna.radiowaves.left.and.right"
        case .posterBoard: return "photo.on.rectangle.angled"
        case .lockQuickActions: return "rectangle.bottomthird.inset.filled"
        case .wallpaperCatalog: return "icloud.and.arrow.down"
        case .keypad: return "circle.grid.3x3"
        case .ringtones: return "bell.badge"
        case .liquidGlass: return "drop"
        case .appBackup: return "externaldrive.badge.timemachine"
        case .cacheCleaner: return "trash"
        case .adBlocker: return "hand.raised"
        case .containerTemplate: return "doc.on.doc"
        case .config: return "gearshape.2"
        case .operations: return "arrow.left.arrow.right"
        case .worseQuery: return "key"
        case .files: return "folder"
        case .aiDiag: return "sparkles"
        case .power: return "battery.75percent"
        case .crash: return "exclamationmark.triangle"
        case .appGroup: return "person.2"
        case .voiceMemos: return "waveform"
        case .tools: return "wrench.and.screwdriver"
        case .credits: return "text.book.closed"
        case .log: return "apple.terminal"
        case .launchAudio: return "play.rectangle"
        }
    }

    var category: String {
        switch self {
        case .gestalt, .catalog, .statusBar, .config, .containerTemplate, .operations, .worseQuery:
            return "システム"
        case .posterBoard, .lockQuickActions, .wallpaperCatalog, .keypad, .ringtones, .liquidGlass, .launchAudio:
            return "外観"
        case .appBackup, .cacheCleaner, .adBlocker, .files, .tools:
            return "ファイルと容量"
        case .aiDiag, .power, .crash, .appGroup, .voiceMemos, .log, .credits:
            return "診断と情報"
        }
    }

    @ViewBuilder var view: some View {
        switch self {
        case .gestalt: GestaltView()
        case .catalog: FeatureCatalogView()
        case .statusBar: StatusBarEditorView()
        case .posterBoard: PosterBoardView()
        case .lockQuickActions: LockScreenQuickActionsView()
        case .wallpaperCatalog: WallpaperCatalogView()
        case .keypad: KeypadView()
        case .ringtones: MediaAndSpringBoardView()
        case .liquidGlass: GlobalPreferencesView()
        case .appBackup: AppDataBackupView()
        case .cacheCleaner: CacheCleanerView()
        case .adBlocker: AdCacheBlockerView()
        case .containerTemplate: ContainerTemplateView()
        case .config: ConfigView()
        case .operations: OperationsView()
        case .worseQuery: WorseQueryAdvancedView()
        case .files: FMRootView()
        case .aiDiag: AppleIntelligenceDiagView()
        case .power: PowerTelemetryView()
        case .crash: CrashDiagnosticsView()
        case .appGroup: AppGroupHubView()
        case .voiceMemos: VoiceMemosAIView()
        case .tools: GestaltPlusToolsView()
        case .credits: GestaltPlusCreditsView()
        case .log: ContentView()
        case .launchAudio: LaunchAudioView()
        }
    }
}

struct GestaltPlusHomeView: View {
    @State private var searchText = ""
    @State private var showSettings = false
    @EnvironmentObject var mgr: ErosionManager
    // 一括適用（2.2.0）
    @State private var pendingCount = 0
    @State private var pendingBatchDiff: [String]? = nil
    @State private var batchNote = ""
    @State private var revertedLines: [String] = []
    @State private var sweepKeys: [String] = []
    @AppStorage(DesiredStateStore.autoDetectKey) private var autoDetect = false
    @State private var desiredNote = ""
    @State private var showReapplyConfirm = false
    @State private var showSweepConfirm = false
    @State private var showCarPlayRestoreConfirm = false

    private var filtered: [GestaltPlusDestination] {
        let all = GestaltPlusDestination.allCases
        guard !searchText.isEmpty else { return all }
        return all.filter {
            $0.title.localizedCaseInsensitiveContains(searchText)
                || $0.subtitle.localizedCaseInsensitiveContains(searchText)
                || $0.category.localizedCaseInsensitiveContains(searchText)
        }
    }

    private var categories: [String] {
        var seen: [String] = []
        for item in filtered where !seen.contains(item.category) { seen.append(item.category) }
        return seen
    }

    var body: some View {
        List {
            Section {
                Label("Gestalt+ 2.3.1（地域変更は本家 GestaltX 方式）", systemImage: "exclamationmark.shield.fill")
                    .foregroundStyle(.red)
                    .font(.headline)
                Text("2.2.4／2.2.5 で、実機がアクティベーションロック画面へ飛ばされ、リカバリーモードでの強制復元が必要になる重大事故が起きました。原因最有力は、書き込み直前の「掃除」（スロット一括同期＋純正キー除去）と、開いただけで全体を書き戻す自動再適用です。")
                    .font(.caption)
                Text("2.3.0で全機能を復活しました（スロット系・セルラー強めのスロット分等）。掃除は「自分が追加した平文キーだけをプレビュー後に除去」に直し、純正キーは消しません。自動再適用は既定OFFで、ONでも開いた時に戻りを検出して知らせるだけ（書き込みは確認後）。希望状態は差分キーだけ保存します。起動直後に勝手に適用しません。CarPlayは標準でアクティベーションロックに飛ぶことが実機で判明したため全部削除しました。")
                    .font(.caption)
                Text("シャッター音は「カメラ音無効化」タブで第1段3スロット／第2段地域変更（本家 GestaltX 方式：RegionCode と販売地域は独立選択、コードのみではサフィックス不触）を単独適用します。実機で判明：LL にすることがアクティベーションロックの犯人です。既に LL の端末はカメラ音タブの「純正 RegionCode へ戻す」を使ってください。バックアップ必須。「安全」とは断定しません。")
                    .font(.caption)
                    .foregroundStyle(.orange)
            } header: {
                Text("事故対策")
            }

            Section {
                Label("CarPlay 標準がアクティベーションロックの犯人です", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red).font(.headline)
                Text("実機で判明：CarPlay 標準（StarkCapability／DeviceSupportsCarPlay2）でアクティベーションロックに飛びます。2.3.0ではCarPlay機能を全部削除しました。既にキーが入っている端末は、下のボタンで純正へ戻してから再起動してください。")
                    .font(.caption).foregroundStyle(.orange)
                Button(role: .destructive) {
                    showCarPlayRestoreConfirm = true
                } label: {
                    Label("CarPlay キーを純正へ戻す", systemImage: "car")
                }
            } header: {
                Text("CarPlay 警告")
            }

            Section {
                dashboard
            } header: {
                Text("端末の状態")
            } footer: {
                Text("Gestalt+ \(AppInfo.appVersion)（build \(AppInfo.appBuild)）— Erosion日本語版の集大成。Bundle IDとバックアップは引き継ぎます。")
            }

            Section {
                if pendingCount > 0 {
                    Label("未適用の変更 \(pendingCount) 件", systemImage: "tray.full.fill")
                        .foregroundStyle(.blue)
                        .font(.subheadline.weight(.semibold))
                    Button {
                        prepareBatchApply()
                    } label: {
                        Label("全部まとめて適用（差分確認つき）", systemImage: "checkmark.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Label("未適用の変更はありません", systemImage: "checkmark.circle")
                        .foregroundStyle(.secondary)
                        .font(.subheadline)
                }
                if !batchNote.isEmpty {
                    Text(batchNote)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button(role: .destructive) {
                    Alertinator.shared.confirmDestructive(
                        title: "他の未適用選択を全部取り消しますか？",
                        body: "機種名・Dynamic Island 位置調整などの選択と、ステージング中の変更、ステータスバーの未適用設定を破棄します。MobileGestalt 本体へは書き込みません（実機の現在値は変わりません）。",
                        destructiveLabel: "全部取り消す"
                    ) {
                        PendingApply.discardAllPendingSelections()
                        pendingCount = PendingApply.pendingCount()
                        batchNote = "未適用選択を取り消しました（書き込みなし）"
                    }
                } label: {
                    Label("他の未適用選択を全部取り消す", systemImage: "trash")
                }
            } header: {
                Text("一括適用")
            } footer: {
                Text("各タブでトグルや選択を変更すると未適用の変更として溜まります。ここから1回で全部適用できます（差分プレビュー→確認→マージ書き込み）。個別画面の即時適用ボタンも残っています。")
            }

            Section {
                Toggle("自動再適用の検出（既定OFF）", isOn: $autoDetect)
                Text("ONでも開いた時に戻りを検出して知らせるだけです。書き込みは下のボタンで確認してから行います。起動直後に勝手に適用しません。")
                    .font(.caption).foregroundStyle(.secondary)
                if revertedLines.isEmpty {
                    Label("戻っている項目はありません", systemImage: "checkmark.circle")
                        .foregroundStyle(.secondary).font(.subheadline)
                } else {
                    Label("戻っている項目が \(revertedLines.count) 件あります", systemImage: "arrow.uturn.backward.circle.fill")
                        .foregroundStyle(.orange).font(.subheadline.weight(.semibold))
                    ForEach(revertedLines.prefix(20), id: \.self) { line in
                        Text(line).font(.system(.caption2, design: .monospaced)).foregroundStyle(.secondary)
                    }
                    Button {
                        showReapplyConfirm = true
                    } label: {
                        Label("差分だけ再適用（確認つき）", systemImage: "arrow.uturn.backward")
                    }
                    .buttonStyle(.borderedProminent)
                }
                Button(role: .destructive) {
                    DesiredStateStore.clear()
                    refreshDesired()
                    desiredNote = "希望状態（差分キー）を消しました"
                } label: {
                    Label("希望状態を消す", systemImage: "trash")
                }
                Divider()
                if sweepKeys.isEmpty {
                    Label("掃除対象の平文キーはありません", systemImage: "checkmark.circle")
                        .foregroundStyle(.secondary).font(.subheadline)
                } else {
                    Label("掃除対象の平文キーが \(sweepKeys.count) 件あります", systemImage: "sparkles")
                        .foregroundStyle(.orange).font(.subheadline.weight(.semibold))
                    ForEach(sweepKeys, id: \.self) { key in
                        Text("・\(key)").font(.system(.caption2, design: .monospaced)).foregroundStyle(.secondary)
                    }
                    Button {
                        showSweepConfirm = true
                    } label: {
                        Label("平文キーだけ掃除（プレビュー確認つき）", systemImage: "sparkles")
                    }
                    .buttonStyle(.bordered)
                }
                Text("掃除は自分が追加した平文キーだけを除去します。純正キーは絶対消しません。スロット一括同期はしません。")
                    .font(.caption).foregroundStyle(.secondary)
                if !desiredNote.isEmpty {
                    Text(desiredNote).font(.caption).foregroundStyle(.secondary)
                }
            } header: {
                Text("希望状態・再適用・掃除")
            }

            Section {
                HStack(spacing: 12) {
                    Button {
                        mgr.shouldRespring = true
                    } label: {
                        Label("再スプリング", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.borderedProminent)
                    NavigationLink(destination: GestaltView()) {
                        Label("純正へ復元", systemImage: "arrow.counterclockwise.shield")
                    }
                    .buttonStyle(.bordered)
                }
            } header: {
                Text("クイック操作")
            }

            ForEach(categories, id: \.self) { category in
                Section(category) {
                    ForEach(filtered.filter { $0.category == category }) { item in
                        NavigationLink(destination: item.view) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                    Text(item.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: item.symbol)
                                    .foregroundStyle(.blue)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Gestalt+")
        .searchable(text: $searchText, prompt: "機能を検索")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showSettings = true
                } label: {
                    Label("設定", systemImage: "gear").labelStyle(.iconOnly)
                }
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .onAppear {
            pendingCount = PendingApply.pendingCount()
            refreshDesired()
            // 起動時は読み取り専用。開いただけでは何も書き込まない。
        }
        .alert("差分だけ再適用しますか？", isPresented: $showReapplyConfirm) {
            Button("キャンセル", role: .cancel) {}
            Button("再適用する") { performReapply() }
        } message: {
            Text(revertedLines.prefix(20).joined(separator: "\n"))
        }
        .alert("CarPlay キーを純正へ戻しますか？", isPresented: $showCarPlayRestoreConfirm) {
            Button("キャンセル", role: .cancel) {}
            Button("純正へ戻す", role: .destructive) { performCarPlayRestore() }
        } message: {
            Text("StarkCapability／DeviceSupportsCarPlay2／DeviceSupportsCarIntegration と強め2の前提キーを、CacheExtra・スロットとも純正値へ戻します。他のキーは触りません。")
        }
        .alert("平文キーだけ掃除しますか？", isPresented: $showSweepConfirm) {
            Button("キャンセル", role: .cancel) {}
            Button("掃除する", role: .destructive) { performSweep() }
        } message: {
            Text("除去する平文キー:\n" + sweepKeys.joined(separator: "\n") + "\n純正キーは消しません。")
        }
        .alert("全部まとめて適用しますか？", isPresented: Binding(
            get: { pendingBatchDiff != nil },
            set: { if !$0 { pendingBatchDiff = nil } })) {
            Button("キャンセル", role: .cancel) { pendingBatchDiff = nil }
            Button("全部適用する") {
                pendingBatchDiff = nil
                performBatchApply()
            }
        } message: {
            Text((pendingBatchDiff ?? []).joined(separator: "\n"))
        }
    }

    // MARK: - 一括適用（2.2.0）

    private func refreshDesired() {
        guard let live = PendingApply.liveDict() else {
            revertedLines = []; sweepKeys = []; return
        }
        revertedLines = DesiredStateStore.revertedLines(live: live)
        sweepKeys = DesiredStateStore.sweepTargets(live: live)
    }

    private func performReapply() {
        guard let live = PendingApply.liveDict(),
              let candidate = DesiredStateStore.candidate(live: live),
              let data = try? PropertyListSerialization.data(
                fromPropertyList: candidate, format: .binary, options: 0) else {
            desiredNote = "再適用候補を作れませんでした"; return
        }
        Task {
            _ = await wq.grantAccessAsync(
                path: MGURL.fsGestaltURL.deletingLastPathComponent().path)
            let res = mgWriteDetailed(data)
            await MainActor.run {
                desiredNote = res.0 ? "差分だけ再適用しました（反映には Respring／冷再起動が必要です）"
                    : "再適用失敗: \(res.1)"
                refreshDesired()
                pendingCount = PendingApply.pendingCount()
            }
        }
    }

    private func performSweep() {
        guard let live = PendingApply.liveDict(),
              let candidate = DesiredStateStore.sweepCandidate(live: live),
              let data = try? PropertyListSerialization.data(
                fromPropertyList: candidate, format: .binary, options: 0) else {
            desiredNote = "掃除候補を作れませんでした"; return
        }
        Task {
            _ = await wq.grantAccessAsync(
                path: MGURL.fsGestaltURL.deletingLastPathComponent().path)
            let res = mgWriteDetailed(data)
            await MainActor.run {
                desiredNote = res.0 ? "平文キーだけ掃除しました" : "掃除失敗: \(res.1)"
                refreshDesired()
            }
        }
    }

    private func performCarPlayRestore() {
        guard let live = PendingApply.liveDict(),
              let data0 = try? PropertyListSerialization.data(
                fromPropertyList: live, format: .binary, options: 0),
              let candidate = (try? PropertyListSerialization.propertyList(
                from: data0, options: [.mutableContainersAndLeaves],
                format: nil)) as? NSMutableDictionary,
              let candExtra = candidate["CacheExtra"] as? NSMutableDictionary else {
            desiredNote = "CarPlay復元候補を作れませんでした"; return
        }
        let keys = [MGKey.stark, MGKey.carPlay2, MGKey.carIntegration,
                    MGKey.telephony, MGKey.cellularTelephony,
                    MGKey.systemTelephonyAnyKind, MGKey.telephonyOverUSB,
                    MGKey.doNotDisturbWhileDriving, MGKey.assistantCapability,
                    MGKey.awdlCapability, MGKey.airplayMirroring,
                    MGKey.cellularDataCapability, MGKey.tetheringCapability]
        let factoryExtra = (NSDictionary(contentsOf: MGURL.savedGestaltURL)?["CacheExtra"] as? NSDictionary) ?? NSDictionary()
        for key in keys {
            if let v = factoryExtra[key] { candExtra[key] = v }
            else { candExtra.removeObject(forKey: key) }
        }
        if case .success((let layout, var cache)) = MGCacheDataCoordinator.shared.resolveValidated(for: live) {
            let savedOrig = NSDictionary(contentsOf: MGURL.savedGestaltURL)
            for key in keys {
                if let idx = layout.featureSlotIndices[key],
                   layout.validateSingleBooleanSlot(idx, in: cache) {
                    let orig = MGCacheDataCoordinator.shared.originalSlotValue(
                        forKey: key, layout: layout, savedOriginalDict: savedOrig) ?? false
                    cache[idx * 8] = orig ? 1 : 0
                }
            }
            candidate["CacheData"] = cache
        }
        guard let data = try? PropertyListSerialization.data(
            fromPropertyList: candidate, format: .binary, options: 0) else {
            desiredNote = "CarPlay復元候補を直列化できませんでした"; return
        }
        Task {
            _ = await wq.grantAccessAsync(
                path: MGURL.fsGestaltURL.deletingLastPathComponent().path)
            let res = mgWriteDetailed(data)
            await MainActor.run {
                desiredNote = res.0 ? "CarPlay キーを純正へ戻しました。再起動してください"
                    : "CarPlay復元失敗: \(res.1)"
                refreshDesired()
            }
        }
    }

    private func prepareBatchApply() {
        let lines = PendingApply.pendingSummaryLines()
        if lines.isEmpty {
            batchNote = "未適用の変更はありません"
            pendingCount = 0
            return
        }
        pendingBatchDiff = ["未適用の変更 \(PendingApply.pendingCount()) 件:"]
            + lines
            + ["確認後にマージ書き込みで一括反映します。反映には Respring／冷再起動が必要な項目があります。"]
    }

    private func performBatchApply() {
        Task {
            let gestaltResult = await PendingApply.applyGestalt()
            let statusBarResult = await PendingApply.applyStatusBar()
            await MainActor.run {
                batchNote = [gestaltResult.1, statusBarResult.1]
                    .joined(separator: "／")
                pendingCount = PendingApply.pendingCount()
            }
        }
    }

    private var dashboard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Image(systemName: "ipad")
                    .font(.system(size: 40))
                    .foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(UIDevice.current.name)")
                        .font(.headline)
                    Text("\(machineName()) ・ \(UIDevice.current.systemName) \(UIDevice.current.systemVersion)（\(buildNumber())）")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            Divider()
            statusRow(
                title: "アクセス経路",
                value: isSplorkRouteActive() ? "Splork（hotd0g）" : "worse_query",
                ok: true)
            statusRow(
                title: "App Group",
                value: group.isEmpty ? "なし（署名で剥がれた可能性）" : group,
                ok: !group.isEmpty)
            statusRow(
                title: "純正バックアップ",
                value: backupExists ? "保管済み（OriginalGestalt.plist）" : "未採取（初回書き込み前に採取されます）",
                ok: backupExists)
            statusRow(
                title: "書き込み可否",
                value: isIOS27_3Beta1()
                    ? "27.3 Beta 1：worse_query 有効（最終対応ビルド）"
                    : (isSplorkRouteActive() ? "Splork経路で到達範囲のみ" : "到達範囲のみ"),
                ok: true)
            if isRunningInLiveContainer() {
                Label("LiveContainer内で実行中。認可に失敗する場合は独立インストールを推奨します。",
                      systemImage: "shippingbox")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 4)
    }

    private var backupExists: Bool {
        FileManager.default.fileExists(atPath: URL.documentsDirectory.appendingPathComponent("OriginalGestalt.plist").path)
    }

    private func statusRow(title: String, value: String, ok: Bool) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(ok ? .green : .orange)
            Text(title).font(.subheadline)
            Spacer()
            Text(value)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
    }
}

struct GestaltPlusCreditsView: View {
    private let credits: [(String, String, String)] = [
        ("Erosion 本家", "jailbreakdotparty", "GPL-3.0"),
        ("Erosion-CN", "Kianuni", "GPL-3.0（土台）"),
        ("GestaltX", "huami1314 / huamidev", "GPL-3.0"),
        ("Facet", "huami1314 / huamidev", "GPL-3.0（iOS 27 ステータスバー archive 形式）"),
        ("GestaltEdit", "frs0n", "GPL-3.0"),
        ("WorstGestalt", "GoldensHQ", "公開ソース（仕様参照）"),
        ("Terrain", "nxtcoreee3", "ライセンス不明のため仕様参照のみ"),
        ("M7C10", "iOSVNNews", "GPL-3.0"),
        ("Regitela", "ichitaso", "GPL-3.0"),
        ("WQFiles", "kolbicz", "GPL-3.0"),
        ("Cardboard", "olaffx", "GPL-3.0"),
        ("worse_query", "forcequitOS", "GPL-3.0"),
        ("hotd0g / Splork", "lostfnm / huami1314", "GPL-3.0"),
        ("Misaka26", "straight-tamago", "ソース非公開のため仕様参照のみ"),
        ("Nugget", "leminlimez", "AGPL-3.0 のため仕様参照のみ"),
    ]

    var body: some View {
        List {
            Section {
                Text("Gestalt+ は、iPadOS 27.3 Beta 1 に対応明記がありコードが公開されている MobileGestalt 系ツールの機能を集めた集大成です。GPL系は出典明記のうえ取り込み、AGPL・閉源・ライセンス不明のものはコードを写さず仕様参照で自前実装しています。")
                    .font(.subheadline)
            }
            Section("出典") {
                ForEach(credits, id: \.0) { credit in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(credit.0).font(.headline)
                        Text("\(credit.1) ・ \(credit.2)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                Text("WorkTweaks は中核コード非公開のため対象外。KAMUI・Gester は 27.3 Beta 1 未対応、mond・Nugget・Misaka26 は対応外のため、機能カタログの仕様参照分だけを維持しています。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("出典とライセンス")
    }
}
