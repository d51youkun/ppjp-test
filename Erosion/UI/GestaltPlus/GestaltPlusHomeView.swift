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
    // 永続化（2.1.1）: 希望状態との食い違い検出と再適用。
    @State private var revertedCount = 0
    @State private var revertedNote = ""
    @State private var pendingReapplyDiff: [String]? = nil
    @State private var persistenceChecked = false
    @State private var persistenceStatus = "未確認（起動時に希望状態と実機状態を比較します）"
    // 一括適用（2.2.0）
    @State private var pendingCount = 0
    @State private var pendingBatchDiff: [String]? = nil
    @State private var batchNote = ""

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
                Label("実験版 2.2.8（2.2.6 対策版＋シャッター音単独実験）", systemImage: "exclamationmark.shield.fill")
                    .foregroundStyle(.red)
                    .font(.headline)
                Text("2.2.4／2.2.5 で、実機がアクティベーションロック画面へ飛ばされ、リカバリーモードでの強制復元が必要になる重大事故が起きました。原因最有力は、書き込み直前の「掃除」（スロット一括同期＋純正キー除去）と、開いただけで希望状態全体を書き戻す自動再適用です。")
                    .font(.caption)
                Text("対策版で無効化したもの：①掃除（スロット一括同期・純正キー除去）全廃 ②自動再適用全廃（起動時は読み取り専用、開いただけでは何も書き込みません）③希望状態の全体書き戻し（CacheData 全体置換）全廃 ④CacheData スロットへの書き込みは原則全廃（CarPlay 強め2・セルラー強めのスロット分などは利用不可）。例外は実験版 2.2.8 の「カメラ音無効化」タブだけで、第1段シャッター音3スロットと第2段地域偽装（RegionCode 1キー、同時適用禁止）を、危険項目解錠＋二重確認＋差分プレビューを経た単独適用のみ許可します ⑤想定外の差分（シャッター音以外のスロット変更・純正キー削除・危険キー追加等）があれば書き込み中止。")
                    .font(.caption)
                Text("シャッター音実験はアプリソースには載せていない手元渡しの実験版です。前回アクティベーションロックに飛ばされリカバリーモード強制復元が必要になった。バックアップ必須。再発の可能性あり。「安全」とは断定しません。適用は自己責任で、必ず事前にバックアップを取ってください。")
                    .font(.caption)
                    .foregroundStyle(.orange)
            } header: {
                Text("事故対策")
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
                        body: "機種名・Dynamic Island 位置調整などの選択と、ステージング中の変更、ステータスバーの未適用設定を破棄します。MobileGestalt 本体へは書き込みません（実機の現在値は変わりません）。希望状態は消しません。",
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
                Text("各タブでトグルや選択を変更すると未適用の変更として溜まります。ここから1回で全部適用できます（差分プレビュー→確認→マージ書き込み）。適用した状態は希望状態として保存されます。個別画面の即時適用ボタンも残っています。")
            }

            Section {
                if !DesiredStateStore.hasDesiredState {
                    Text("希望状態はまだ保存されていません。一度 Gestalt+ で適用すれば希望状態（CacheExtra のみ）が保存され、戻った項目をここで検出できます。再適用は手動・差分確認つきのみです（自動再適用は事故対策で全廃しました）。")
                        .font(.caption)
                        .foregroundStyle(.orange)
                } else if revertedCount > 0 {
                    Label("戻っている項目が \(revertedCount) 件あります", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.subheadline.weight(.semibold))
                    if !revertedNote.isEmpty {
                        Text(revertedNote)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        prepareReapply()
                    } label: {
                        Label("全部再適用（差分確認つき）", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Label("希望状態と一致しています", systemImage: "checkmark.shield.fill")
                        .foregroundStyle(.green)
                        .font(.subheadline)
                }
                Text(persistenceStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if DesiredStateStore.hasDesiredState {
                    Button {
                        prepareReapply()
                    } label: {
                        Label("手動で再適用（差分確認つき）", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .buttonStyle(.bordered)
                }
                if DesiredStateStore.hasDesiredState {
                    Button(role: .destructive) {
                        Alertinator.shared.confirmDestructive(
                            title: "希望状態を全部消しますか？",
                            body: "保存された希望状態プロファイルを削除します。MobileGestalt 本体へは書き込みません（実機の現在値は変わりません）。戻り検出・手動再適用の材料は無くなります。希望状態が残っていてもカメラ音の単独適用は止めません。",
                            destructiveLabel: "希望状態を全部消す"
                        ) {
                            DesiredStateStore.clear()
                            revertedCount = 0
                            revertedNote = ""
                            persistenceStatus = "希望状態を消しました（書き込みなし）"
                            checkPersistence()
                        }
                    } label: {
                        Label("希望状態を全部消す", systemImage: "trash")
                    }
                }
                Text("自動再適用は事故対策で全廃しました。起動時は読み取り専用で、開いただけでは何も書き込みません。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button {
                    Task {
                        _ = await wq.grantAccessAsync(path: MGURL.fsGestaltURL.deletingLastPathComponent().path)
                        await MainActor.run {
                            UIPasteboard.general.string = mgPersistenceDiagnosticText()
                            revertedNote = "永続化診断をコピーしました（読み取り専用です）"
                        }
                    }
                } label: {
                    Label("永続化診断をコピー（読み取り専用）", systemImage: "doc.on.doc")
                }
                if DesiredStateStore.hasDesiredState {
                    ShareLink(item: DesiredStateStore.fileURL) {
                        Label("希望状態プロファイルを書き出し", systemImage: "square.and.arrow.up")
                    }
                }
                Text("読み込みは「集大成ツール→Tweakプロファイル」から希望状態ファイルをプロファイルとして適用できます（CacheExtra を現在の実機状態へマージします）。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } header: {
                Text("永続化（希望状態）")
            } footer: {
                Text("永続化：起動時は希望状態（CacheExtra のみ）と実機状態を比較して表示するだけの読み取り専用です。自動再適用・全体書き戻しは事故対策で全廃したままです。シャッター音3スロットは希望状態へ保存せず、自動再適用もしません。再適用は手動ボタンから差分プレビュー→確認→差分キーだけ書き込み→読回検証の順でのみ行います。再起動で編集が残るかどうかは未確定で、残すための掃除や自動書き戻しはもう行いません。編集は Gestalt+ 一本化が前提です。適用は自己責任、バックアップ必須です。")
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
            // 対策版 2.2.6: 起動時は読み取り専用。開いただけでは
            // 何も書き込まない（自動再適用・既定ON移行は全廃）。
            checkPersistence()
        }
        .onReceive(NotificationCenter.default.publisher(
            for: UIApplication.didBecomeActiveNotification)) { _ in
            checkPersistence()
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
        .alert("全部再適用しますか？", isPresented: Binding(
            get: { pendingReapplyDiff != nil },
            set: { if !$0 { pendingReapplyDiff = nil } })) {
            Button("キャンセル", role: .cancel) { pendingReapplyDiff = nil }
            Button("再適用する") {
                pendingReapplyDiff = nil
                performReapply()
            }
        } message: {
            Text((pendingReapplyDiff ?? []).joined(separator: "\n"))
        }
    }

    // MARK: - 一括適用（2.2.0）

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
                checkPersistence()
            }
        }
    }

    // MARK: - 永続化（希望状態）

    private func liveDict() -> NSDictionary? {
        guard let data = try? Data(contentsOf: MGURL.fsGestaltURL),
              let dict = (try? PropertyListSerialization.propertyList(
                from: data, options: [], format: nil)) as? NSDictionary else {
            return nil
        }
        return dict
    }

    private func checkPersistence() {
        Task {
            let grant = await wq.grantAccessAsync(path: MGURL.fsGestaltURL.deletingLastPathComponent().path)
            await MainActor.run {
                guard DesiredStateStore.hasDesiredState else {
                    persistenceStatus = "希望状態が未保存です。一度適用すれば戻り検出ができるようになります（自動では戻しません）"
                    revertedCount = 0
                    return
                }
                guard let live = liveDict() else {
                    persistenceStatus = "MobileGestalt を読めませんでした（認可: \(grant.1)）。署名・App Group を確認してください"
                    revertedNote = persistenceStatus
                    return
                }
                let keys = DesiredStateStore.revertedKeys(live: live)
                var count = keys.count
                var notes: [String] = []
                if !keys.isEmpty {
                    notes.append("Gestalt キー \(keys.count) 件が希望状態と食い違っています")
                }
                if DesiredStateStore.statusBarReverted() {
                    count += 1
                    notes.append("ステータスバー上書きファイルが消えています")
                }
                revertedCount = count
                revertedNote = notes.joined(separator: "／")
                if count == 0 {
                    persistenceStatus = "希望状態と一致しています（戻りなし）"
                    persistenceChecked = true
                } else {
                    // 対策版 2.2.6: 自動では書き込まない。手動・差分確認のみ。
                    persistenceStatus = "戻っている項目が \(count) 件あります。再適用する場合は手動ボタンから差分を確認してください（自動再適用は全廃済み）"
                }
            }
        }
    }

    private func prepareReapply() {
        guard let live = liveDict(),
              let candidate = DesiredStateStore.mergedCandidate(live: live) else {
            revertedNote = "希望状態または現在の MobileGestalt を読めませんでした"
            return
        }
        let diffs = mgComputeDiff(from: live, to: candidate)
        if diffs.isEmpty {
            revertedNote = "差分はありません（ステータスバー分はステータスバー編集で再適用してください）"
            return
        }
        let lines = diffs.prefix(20).map { "・\($0.label): \($0.beforeText) → \($0.afterText)" }
        pendingReapplyDiff = ["変更 \(diffs.count) 件:"]
            + lines
            + (diffs.count > 20 ? ["…ほか \(diffs.count - 20) 件"] : [])
            + ["差分キーだけを書き込みます。CacheData（スロット）は触りません。ステータスバー上書きも再適用します。適用は自己責任、バックアップ必須です。"]
    }

    private func performReapply() {
        Task {
            let grant = await wq.grantAccessAsync(path: MGURL.fsGestaltURL.deletingLastPathComponent().path)
            await MainActor.run {
                guard DesiredStateStore.hasDesiredState else {
                    persistenceStatus = "希望状態が未保存のため再適用できません。一度適用してください"
                    return
                }
                guard let live = liveDict(),
                      let candidate = DesiredStateStore.mergedCandidate(live: live),
                      let data = try? PropertyListSerialization.data(
                        fromPropertyList: candidate, format: .binary, options: 0) else {
                    persistenceStatus = "再適用候補を作れませんでした（認可: \(grant.1)）"
                    revertedNote = persistenceStatus
                    return
                }
                let res = mgWriteDetailed(data)
                guard res.0 else {
                    persistenceStatus = "再適用失敗: \(res.1)"
                    revertedNote = persistenceStatus
                    return
                }
                DesiredStateStore.save(candidate: candidate)
                // 読回検証: 書いた直後に実機状態を読み直して残差分を数える
                let remaining = liveDict().map { DesiredStateStore.revertedKeys(live: $0).count } ?? -1
                Task {
                    let sb = await PendingApply.applyStatusBar()
                    await MainActor.run {
                        persistenceStatus = remaining == 0
                            ? "再適用成功・読回検証OK（希望状態と一致）。反映には Respring が必要な場合があります（\(sb.1)）"
                            : "再適用は書けましたが読回で残差分 \(remaining) 件あります。反映には Respring が必要な場合があります（\(sb.1)）"
                        revertedNote = persistenceStatus
                        revertedCount = max(remaining, 0)
                    }
                }
            }
        }
    }

    private var backupExists: Bool {
        FileManager.default.fileExists(
            atPath: URL.documentsDirectory.appendingPathComponent("OriginalGestalt.plist").path)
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
