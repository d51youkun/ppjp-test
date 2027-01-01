//
//  CameraShutterMuteView.swift
//  Gestalt+ 2.2.8 実験版 — 「カメラ音無効化」専用タブ
//
//  シャッター音関係は全部このタブに集約する:
//  - 第1段: CacheData スロット3件だけの単独トグル
//    （DeviceSupportsRegionalCameraShutterRelaxation=true /
//     KeyboardMutePreservesRegionalShutterClickBehavior=false /
//     同 LegacyDevices=false。OFF は純正バックアップ値へ）
//  - 第2段: 本家 GestaltX 方式の地域変更（RegionCode と
//    販売地域は独立選択。コードのみではサフィックス不触。
//    GPL-3.0、huamidev）
//  - 診断コピー、純正復元、キャッシュ再構築、リスク表示
//  第1段と第2段は同時適用禁止（どちらか一方のみ）。
//  どちらも危険項目解錠＋二重確認＋差分プレビュー＋適用前
//  スナップショット＋読回検証＋ロールバックを経た単独適用のみ。
//  他の未適用変更がある場合は中止する。掃除・全体書き戻しは
//  2.2.6 対策版のまま全廃を維持する。
//

import SwiftUI
import UIKit

struct CameraShutterMuteView: View {
    @EnvironmentObject private var mgr: ErosionManager
    @StateObject private var store = GestaltStore.shared

    @State private var hasWriteAccess = false
    @State private var isGrantingAccess = false
    @State private var grantNote = "MobileGestalt へのアクセスを確認中です"
    @State private var hasLoaded = false
    @State private var refreshTick = 0

    /// 危険項目の解錠（機能カタログと共通の保存キー）。
    @AppStorage("catalogDangerUnlock") private var dangerUnlock = false

    private enum Kind {
        case shutter
        case region
        var title: String {
            switch self {
            case .shutter: return "シャッター音3スロット（第1段）"
            case .region: return "地域変更（GestaltX方式・第2段）"
            }
        }
    }

    private struct Payload: Identifiable {
        let id = UUID()
        let kind: Kind
        let enabled: Bool
        var regionCodeID: String = "keep"
        var salesRegionID: String = "keep"
        var restoreFactoryRegion: Bool = false
        let diffs: [MGDiffItem]
        let changedCount: Int
    }

    @State private var regionCodeID = "keep"
    @State private var salesRegionID = "keep"

    @State private var preparedPayload: Payload? = nil
    @State private var diffPayload: Payload? = nil
    @State private var showConfirm1 = false
    @State private var showConfirm2 = false

    var body: some View {
        List {
            riskSection
            statusSection
            pendingSection
            shutterSection
            regionSection
            restoreSection
        }
        .navigationTitle("カメラ音無効化")
        .navigationBarTitleDisplayMode(.inline)
        .alert(confirmTitle(step: 1), isPresented: $showConfirm1) {
            Button("キャンセル", role: .cancel) { preparedPayload = nil }
            Button("差分プレビューを見る", role: .destructive) {
                diffPayload = preparedPayload
                preparedPayload = nil
            }
        } message: {
            Text(confirmMessage(step: 1))
        }
        .sheet(item: $diffPayload) { payload in
            NavigationStack {
                List {
                    Section {
                        ForEach(payload.diffs) { item in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(item.label)
                                    .font(.subheadline.weight(.semibold))
                                Text(item.keyPath)
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                Text("変更前：\(item.beforeText)")
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                Text("変更後：\(item.afterText)\(item.beforeText == item.afterText ? "（変更なし）" : "")")
                                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                            }
                            .padding(.vertical, 4)
                        }
                    } header: {
                        Text(payload.kind == .shutter
                             ? "シャッター音3スロットのみ（全3件・変更\(payload.changedCount)件）"
                             : "地域キーのみ（変更\(payload.changedCount)件）")
                    } footer: {
                        Text(payload.kind == .shutter
                             ? "この3スロット以外の差分が混ざった場合は、書き込み直前の中央ガードで中止します。CacheExtra・地域・規制モデルには触れません。"
                             : "GestaltX方式：コードのみの変更では販売地域サフィックスに触れません。販売地域を選んだ場合だけ存在するサフィックスキーへ書きます。規制モデルは変更しません。地域キー以外の差分が混ざった場合は中央ガードで中止します。")
                        Text("「最終確認へ進む」のあと、もう一度確認してから、適用前スナップショット保存→原位書き込み→読回検証の順で書きます。検証に失敗した場合は自動で変更前へ戻します。")
                    }
                }
                .navigationTitle("差分プレビュー")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("キャンセル") { diffPayload = nil }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("最終確認へ進む") {
                            preparedPayload = payload
                            diffPayload = nil
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                                showConfirm2 = true
                            }
                        }
                        .fontWeight(.semibold)
                    }
                }
            }
        }
        .alert(confirmTitle(step: 2), isPresented: $showConfirm2) {
            Button("キャンセル", role: .cancel) { preparedPayload = nil }
            Button("スナップショットを取って書き込む", role: .destructive) {
                if let payload = preparedPayload {
                    preparedPayload = nil
                    commit(payload)
                }
            }
        } message: {
            Text(confirmMessage(step: 2))
        }
        .onAppear { loadIfNeeded() }
    }

    private func confirmTitle(step: Int) -> String {
        let kind = preparedPayload?.kind.title ?? "カメラ音無効化"
        return "\(kind)を適用しますか？（確認 \(step)／2）"
    }

    private func confirmMessage(step: Int) -> String {
        guard let payload = preparedPayload else { return "" }
        switch payload.kind {
        case .shutter:
            return "\(MGShutterExperiment.riskText)。\n\n書き換えるのはシャッター音3スロットだけです（DeviceSupportsRegionalCameraShutterRelaxation=true / KeyboardMutePreservesRegionalShutterClickBehavior=false / 同 LegacyDevices=false。OFF の場合は純正バックアップの3スロット値へ戻します）。CacheExtra・地域（RegionCode）・規制モデル・Supervised Mode には触れません。地域偽装（第2段）と同時適用はしません。"
        case .region:
            return "\(MGGestaltXRegion.riskText)。\n\n本家 GestaltX 方式で地域キーを書き換えます（RegionCode と販売地域は独立選択。コードのみでは販売地域サフィックスに触れません）。規制モデル・Supervised Mode には触れません。シャッター音3スロット（第1段）と同時適用はしません。"
        }
    }

    // MARK: - セクション

    private var riskSection: some View {
        Section {
            Label("Gestalt+ 2.3.1（地域変更は本家 GestaltX 方式）",
                  systemImage: "exclamationmark.shield.fill")
                .foregroundStyle(.red)
                .font(.headline)
            Text("前回アクティベーションロックに飛ばされリカバリーモード強制復元が必要になった。バックアップ必須。再発の可能性あり。「安全」とは断定しません。")
                .font(.caption)
                .foregroundStyle(.orange)
            Text("やり方：第1段（3スロット）だけを試す→冷再起動→消音モードで撮影して確認。地域変更（第2段）は本家 GestaltX 方式です。実機で判明：LL にすることがアクティベーションロックの犯人なので、既定は「変更しない」です。既に LL の端末は下の「純正 RegionCode へ戻す」を使ってください。同時適用は禁止です。")
                .font(.caption)
            Toggle("危険項目の解錠", isOn: $dangerUnlock)
            Text(dangerUnlock
                 ? "解錠中：第1段・第2段を変更できます（各々二重確認＋差分プレビュー必須）。"
                 : "ガード中：第1段・第2段は「危険項目の解錠」を ON にした場合のみ変更できます。")
                .font(.caption)
                .foregroundStyle(.secondary)
        } header: {
            HeaderLabel("リスクと前提", symbol: "exclamationmark.triangle")
        }
    }

    private var statusSection: some View {
        Section {
            HStack(spacing: 10) {
                Image(systemName: hasWriteAccess ? "checkmark.shield.fill" : "lock.circle.fill")
                    .foregroundStyle(hasWriteAccess ? .green : .orange)
                    .font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(hasWriteAccess ? "書き込み可能（差分確認つき）" : "書き込み不可")
                        .font(.subheadline.weight(.semibold))
                    Text(grantNote)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if isGrantingAccess { ProgressView() }
            }
            LabeledContent("端末", value: machineName())
            LabeledContent("システム", value: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)（\(buildNumber())）")
            LabeledContent("純正バックアップ", value: fm.fileExists(atPath: MGURL.savedGestaltURL.path) ? "保存済み（上書きしません）" : "未保存（初回読み込み時に保存）")
        } header: {
            HeaderLabel("状態", symbol: "info.circle")
        }
    }


    /// 未適用選択の破棄（2.2.8）。書き込みなし。
    /// 希望状態・再適用・戻り検出は全廃した（旧データは起動時に破棄）。
    private var pendingSection: some View {
        let _ = refreshTick
        let catalogLabels = PendingApply.catalogSelectionPendingLabels()
        let gestaltCount = PendingApply.gestaltPendingDiffs().count
        let statusBarPending = PendingApply.statusBarHasPending()
        let hasPending = !catalogLabels.isEmpty || gestaltCount > 0 || statusBarPending
        var parts: [String] = []
        if gestaltCount > 0 { parts.append("Gestalt \(gestaltCount)件") }
        parts.append(contentsOf: catalogLabels)
        if statusBarPending { parts.append("ステータスバー") }
        let pendingSummary = parts.joined(separator: "、")
        return Section {
            if hasPending {
                Text("他の未適用変更（実差分）: \(pendingSummary)")
                    .font(.caption)
                    .foregroundStyle(.orange)
            } else {
                Text("他の未適用変更（実差分）はありません。適用済みで現在値と一致する選択は未適用に数えません。")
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
                    refreshTick += 1
                    Haptic.shared.notify(.success)
                }
            } label: {
                Label("他の未適用選択を全部取り消す", systemImage: "trash")
            }
        } header: {
            HeaderLabel("未適用選択", symbol: "tray")
        }
    }

    private var shutterSection: some View {
        let _ = refreshTick
        let live = PendingApply.liveDict()
        let enabled = live.flatMap { MGShutterExperiment.isEnabled(live: $0) }
        let binding = Binding<Bool>(
            get: { enabled ?? false },
            set: { request(kind: .shutter, enabled: $0) }
        )
        return Section {
            PlainToggle(
                "シャッター音無効化（第1段・3スロット単独適用）",
                subtitle: dangerUnlock
                    ? "3スロットだけを単独で書き換えます。一括適用には含まれません。\(MGShutterExperiment.riskText)"
                    : "ガード中：上の「危険項目の解錠」を ON にした場合のみ変更できます。\(MGShutterExperiment.riskText)",
                infoType: .warning,
                infoTitle: "第1段（3スロット）について",
                infoMessage: "\(MGShutterExperiment.riskText)。\n\n内容は3スロットだけです。DeviceSupportsRegionalCameraShutterRelaxation=true、KeyboardMutePreservesRegionalShutterClickBehavior=false、同 LegacyDevices=false。OFF は純正バックアップの3スロット値へ戻します。CacheExtra・地域（RegionCode）・規制モデル・Supervised Mode には触れません。掃除・自動再適用・全体書き戻しは全廃したままです。\n\n手順：他の未適用変更を全部片付ける→危険項目を解錠→このトグル→確認1→差分プレビュー（3スロットのみ）→確認2→書き込み→冷再起動（電源オフ→オン）→消音モードで撮影してシャッター音と Siri AI・アクティベーションを確認。異常時は下の純正復元／キャッシュ再構築→冷再起動。効くかどうかは実機未確認です。",
                isOn: binding
            )
            .disabled(!hasWriteAccess || !hasLoaded || enabled == nil)
            if enabled == nil {
                Text("シャッター音3スロットを解決できないため利用不可です（実機のシステムライブラリとキャッシュの検証に失敗）。")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            if let live {
                Text(MGShutterExperiment.diagnosticLines(live: live).joined(separator: "\n"))
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        } header: {
            HeaderLabel("第1段：シャッター音3スロット", symbol: "speaker.slash")
        } footer: {
            Text("まず第1段だけを試してください。第2段（地域偽装）と同時には使えません。")
        }
    }

    private var regionSection: some View {
        let _ = refreshTick
        let live = PendingApply.liveDict()
        let isLL = live.map { MGGestaltXRegion.isLL(live: $0) } ?? false
        return Section {
            if isLL {
                Label("警告：RegionCode が LL になっています。実機で判明：LL がアクティベーションロックの犯人です。再起動前に純正へ戻すことを強く推奨します。",
                      systemImage: "exclamationmark.octagon.fill")
                    .foregroundStyle(.red)
                    .font(.caption.weight(.semibold))
                Button(role: .destructive) {
                    requestRegionRestoreFactory()
                } label: {
                    Label("純正 RegionCode へ戻す（コードのみ・サフィックス不触）",
                          systemImage: "arrow.counterclockwise.shield.fill")
                }
                .disabled(!hasWriteAccess || !hasLoaded)
            }
            Picker("RegionCode（GestaltX）", selection: $regionCodeID) {
                ForEach(MGGestaltXRegion.presets) { preset in
                    Text(preset.id == "keep" ? preset.title
                         : "\(preset.title)（\(preset.code)）").tag(preset.id)
                }
            }
            Picker("販売地域（GestaltX・任意）", selection: $salesRegionID) {
                ForEach(MGGestaltXRegion.presets) { preset in
                    Text(preset.id == "keep" ? preset.title
                         : "\(preset.title)（\(preset.info)）").tag(preset.id)
                }
            }
            Text("本家 GestaltX 方式：RegionCode と販売地域は独立選択。コードのみの変更では販売地域サフィックス（RegionInfo／RegionInfoFromSysconfig）に触れません。販売地域を選んだ場合だけ、存在するサフィックスキーへ書きます。規制モデルは変更しません。\(MGGestaltXRegion.riskText)")
                .font(.caption)
                .foregroundStyle(.orange)
            Button {
                requestRegion()
            } label: {
                Label("地域変更を適用（差分プレビューつき）", systemImage: "globe")
            }
            .disabled(!hasWriteAccess || !hasLoaded
                      || (regionCodeID == "keep" && salesRegionID == "keep"))
            if let live {
                Text(MGGestaltXRegion.diagnosticLines(live: live).joined(separator: "\n"))
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        } header: {
            HeaderLabel("第2段：地域変更（GestaltX方式）", symbol: "globe")
        } footer: {
            Text("第1段と同時適用禁止です。LL はアクティベーションロックの犯人と実機で判明しています。既定は「変更しない」です。")
        }
    }

    private var restoreSection: some View {
        Section {
            Button {
                copyDiagnostics()
            } label: {
                Label("診断を全部コピー（第1段＋地域）", systemImage: "doc.on.doc")
            }
            Button {
                promptFactoryRestore()
            } label: {
                Label("ワンタップで純正へ復元", systemImage: "arrow.counterclockwise.shield.fill")
            }
            .disabled(!hasWriteAccess)
            Button(role: .destructive) {
                Alertinator.shared.alert(
                    title: "クリアしてキャッシュを再構築しますか？",
                    body: "システムの MobileGestalt キャッシュを削除し、次回の冷再起動（電源オフ→オン）でハードウェアから純正状態を再生成します。シャッター音・地域も純正へ戻ります。Respring では不十分です。純正バックアップはアーカイブへ退避され、汚染されません。",
                    actionLabel: "再構築を準備する",
                    action: {
                        switch mgExecuteCleanCacheRebuild() {
                        case .success:
                            Alertinator.shared.alert(
                                title: "再構築の準備ができました",
                                body: "アプリを終了し、電源を切ってから入れ直してください（冷再起動）。",
                                showCancel: false,
                                actionLabel: "終了して手動再起動",
                                action: { exitinator() }
                            )
                        case .failure(let err):
                            Alertinator.shared.alert(title: "再構築に失敗しました", body: err.localizedDescription)
                        }
                    }
                )
            } label: {
                Label("クリアしてキャッシュを再構築", systemImage: "trash")
            }
            .disabled(!hasWriteAccess)
            Button {
                mgr.shouldRespring = true
            } label: {
                Label("再スプリング", systemImage: "arrow.clockwise")
            }
        } header: {
            HeaderLabel("診断と純正復元", symbol: "shield.lefthalf.filled")
        } footer: {
            Text("異常時はまず該当トグルを OFF にして冷再起動。それでも戻らなければ純正復元、それでもダメならキャッシュ再構築→冷再起動の順で戻してください。")
        }
    }

    private func copyDiagnostics() {
        guard let live = PendingApply.liveDict() else {
            Alertinator.shared.alert(title: "診断を読めません", body: "MobileGestalt を読み直せなかったため中止しました。")
            return
        }
        UIPasteboard.general.string =
            "Gestalt+ カメラ音無効化診断（2.3.1・GestaltX方式）\n" +
            MGShutterExperiment.diagnosticLines(live: live).joined(separator: "\n") +
            "\n" +
            MGGestaltXRegion.diagnosticLines(live: live).joined(separator: "\n")
        Haptic.shared.notify(.success)
    }

    // MARK: - 読み込み

    private func loadIfNeeded() {
        guard !hasLoaded, !isGrantingAccess else {
            refreshTick += 1
            return
        }
        if fm.isWritableFile(atPath: MGURL.fsGestaltURL.path) {
            hasWriteAccess = true
            grantNote = "MobileGestalt へ書き込めます。変更は差分確認後にのみ書き込みます"
            finishLoad()
            return
        }
        isGrantingAccess = true
        Task {
            let res = await wq.grantAccessAsync(path: MGURL.fsGestaltURL.deletingLastPathComponent().path)
            isGrantingAccess = false
            hasWriteAccess = res.0 || fm.isWritableFile(atPath: MGURL.fsGestaltURL.path)
            if hasWriteAccess {
                grantNote = "MobileGestalt へ書き込めます。変更は差分確認後にのみ書き込みます"
            } else if res.1 == -1 {
                grantNote = "利用不可：署名に使える App Group がありません。KSign では「証明書 Bundle ID を使う」を有効にして再署名するか、AppNextStore 署名を使ってください"
            } else if res.1 == -8 {
                grantNote = "利用不可：証明書に Siri 権限が無い、または「ショートカット」アプリがありません"
            } else {
                grantNote = "利用不可：書き込み認可に失敗しました（コード \(res.1)）。アプリを再起動して再試行してください"
            }
            finishLoad()
        }
    }

    private func finishLoad() {
        // 純正バックアップが無い場合だけ初回採取する。既存は上書きしない。
        // ステージング（mgCurrentDict）には触れない（他の未適用変更を
        // 消して単独適用の前提確認をすり抜けさせないため）。
        if let data = try? Data(contentsOf: MGURL.fsGestaltURL),
           mgValidatePlistData(data).0 {
            _ = try? mgEnsureOriginalBackupWithVault(liveData: data)
            if let live = PendingApply.liveDict() {
                MGCacheDataCoordinator.shared.recordBaselineIfNeeded(
                    liveDict: live,
                    savedOriginalDict: NSDictionary(contentsOf: MGURL.savedGestaltURL))
            }
        }
        hasLoaded = true
        refreshTick += 1
    }

    // MARK: - 単独適用の前提

    /// 他の未適用変更（実差分）があれば理由を返す（2.2.8）。
    /// 判定は実機の現在値との実差分のみ。適用済みで現在値と
    /// 一致する選択は未適用に数えない。
    private func otherPendingReason(kind: Kind) -> String? {
        if PendingApply.statusBarHasPending() {
            return "ステータスバーの未適用変更があります"
        }
        let gestaltDiffs = PendingApply.gestaltPendingDiffs()
        if !gestaltDiffs.isEmpty {
            return "Gestalt の未適用変更が\(gestaltDiffs.count)件あります（\(gestaltDiffs.prefix(5).map { $0.label }.joined(separator: "、"))）"
        }
        let catalogLabels = PendingApply.catalogSelectionPendingLabels()
        if !catalogLabels.isEmpty {
            return "\(catalogLabels.joined(separator: "、"))の未適用選択があります（実機の現在値と食い違い）"
        }
        return nil
    }

    private func prepare(kind: Kind, live: NSDictionary, enabled: Bool)
        -> (candidate: NSMutableDictionary, diffs: [MGDiffItem], changedCount: Int, error: String?) {
        switch kind {
        case .shutter:
            let (prepared, error) = MGShutterExperiment.prepare(live: live, enabled: enabled)
            guard let prepared else { return (NSMutableDictionary(), [], 0, error) }
            return (prepared.candidate, prepared.diffs, prepared.changedCount, nil)
        case .region:
            let (prepared, error) = MGGestaltXRegion.prepare(
                live: live, regionCodeID: regionCodeID, salesRegionID: salesRegionID)
            guard let prepared else { return (NSMutableDictionary(), [], 0, error) }
            return (prepared.candidate, prepared.diffs, prepared.changedCount, nil)
        }
    }

    private func request(kind: Kind, enabled: Bool) {
        guard dangerUnlock else {
            Alertinator.shared.alert(
                title: "危険項目の解錠が必要です",
                body: "\(kind.title)は、上の「危険項目の解錠」を ON にした場合のみ変更できます。前回アクティベーションロックに飛ばされリカバリーモード強制復元が必要になった。バックアップ必須。再発の可能性あり。")
            return
        }
        guard hasWriteAccess, hasLoaded else {
            Alertinator.shared.alert(
                title: "書き込みできません",
                body: "MobileGestalt への書き込み認可と読み込みが完了してから試してください。")
            return
        }
        guard let live = PendingApply.liveDict() else {
            Alertinator.shared.alert(
                title: "実機状態を読めません",
                body: "MobileGestalt を読み直せなかったため中止しました。")
            return
        }
        // 第1段と第2段の同時適用禁止（ON 方向のみ。OFF は常に許可）。
        if enabled, kind == .shutter,
           MGGestaltXRegion.isLL(live: live) {
            Alertinator.shared.alert(
                title: "RegionCode が LL のため中止しました",
                body: "LL はアクティベーションロックの犯人と実機で判明しています。先に「純正 RegionCode へ戻す」で戻して冷再起動してから試してください。")
            return
        }
        if enabled, kind == .region,
           MGShutterExperiment.isEnabled(live: live) == true {
            Alertinator.shared.alert(
                title: "シャッター音（第1段）が ON のため中止しました",
                body: "地域偽装（第2段）とシャッター音3スロット（第1段）は同時適用禁止です。先に第1段を OFF にして冷再起動し、どちらか一方だけを試してください。")
            return
        }
        if let reason = otherPendingReason(kind: kind) {
            Alertinator.shared.alert(
                title: "他の未適用変更があるため中止しました",
                body: "\(reason)。カメラ音無効化は他の変更と同時適用しません。未適用選択を取り消す（書き込みなし）か、先に適用して、実差分の未適用が0件になってから単独で試してください。",
                actionLabel: "他の未適用選択を全部取り消す",
                action: {
                    PendingApply.discardAllPendingSelections()
                    refreshTick += 1
                    Haptic.shared.notify(.success)
                })
            return
        }
        let prepared = prepare(kind: kind, live: live, enabled: enabled)
        guard prepared.error == nil else {
            Alertinator.shared.alert(
                title: "\(kind.title)を中止しました",
                body: prepared.error ?? "候補を作れませんでした。")
            return
        }
        guard prepared.changedCount > 0 else {
            Alertinator.shared.alert(
                title: "変更はありません",
                body: kind == .shutter
                    ? (enabled
                        ? "シャッター音3スロットは既に目標値（true / false / false）です。書き込みません。"
                        : "シャッター音3スロットは既に純正バックアップ値です。書き込みません。")
                    : "地域キーは既に選択値です。書き込みません。")
            return
        }
        preparedPayload = Payload(kind: kind, enabled: enabled,
                                  regionCodeID: regionCodeID,
                                  salesRegionID: salesRegionID,
                                  diffs: prepared.diffs,
                                  changedCount: prepared.changedCount)
        showConfirm1 = true
    }


    private func requestRegion() {
        request(kind: .region, enabled: true)
    }

    private func requestRegionRestoreFactory() {
        guard dangerUnlock else {
            Alertinator.shared.alert(
                title: "危険項目の解錠が必要です",
                body: "上の「危険項目の解錠」を ON にしてから試してください。")
            return
        }
        guard hasWriteAccess, hasLoaded, let live = PendingApply.liveDict() else {
            Alertinator.shared.alert(title: "書き込みできません",
                                    body: "読み込み完了後に試してください。")
            return
        }
        if let reason = otherPendingReason(kind: .region) {
            Alertinator.shared.alert(
                title: "他の未適用変更があるため中止しました",
                body: "\(reason)。単独適用のみです。",
                actionLabel: "他の未適用選択を全部取り消す",
                action: {
                    PendingApply.discardAllPendingSelections()
                    refreshTick += 1
                })
            return
        }
        let (prepared, error) = MGGestaltXRegion.prepareRestoreFactory(live: live)
        guard let prepared, error == nil else {
            Alertinator.shared.alert(title: "純正へ戻せません",
                                    body: error ?? "候補を作れませんでした。")
            return
        }
        guard prepared.changedCount > 0 else {
            Alertinator.shared.alert(title: "変更はありません",
                                    body: "RegionCode は既に純正値です。")
            return
        }
        regionCodeID = MGGestaltXRegion.presets
            .first { $0.code == MGGestaltXRegion.factoryCode() }?.id ?? "keep"
        salesRegionID = "keep"
        preparedPayload = Payload(kind: .region, enabled: false,
                                  regionCodeID: regionCodeID,
                                  salesRegionID: "keep",
                                  restoreFactoryRegion: true,
                                  diffs: prepared.diffs,
                                  changedCount: prepared.changedCount)
        showConfirm1 = true
    }

    private func commit(_ payload: Payload) {
        guard dangerUnlock else {
            Alertinator.shared.alert(
                title: "危険項目の解錠が外れているため中止しました",
                body: "解錠し直して、最初から試してください。")
            return
        }
        if let reason = otherPendingReason(kind: payload.kind) {
            Alertinator.shared.alert(
                title: "他の未適用変更があるため中止しました",
                body: "\(reason)。カメラ音無効化は単独適用のみです。")
            return
        }
        guard let liveBytes = try? Data(contentsOf: MGURL.fsGestaltURL),
              let live = (try? PropertyListSerialization.propertyList(
                from: liveBytes, options: [], format: nil)) as? NSDictionary else {
            Alertinator.shared.alert(
                title: "実機状態を読めません",
                body: "MobileGestalt を読み直せなかったため中止しました。")
            return
        }
        if payload.kind == .region {
            regionCodeID = payload.regionCodeID
            salesRegionID = payload.salesRegionID
        }
        let prepared = prepare(kind: payload.kind, live: live, enabled: payload.enabled)
        guard prepared.error == nil else {
            Alertinator.shared.alert(
                title: "\(payload.kind.title)を中止しました",
                body: prepared.error ?? "候補を作れませんでした。")
            return
        }
        let previewSignature = payload.diffs.map {
            "\($0.label)|\($0.beforeText)|\($0.afterText)"
        }
        let freshSignature = prepared.diffs.map {
            "\($0.label)|\($0.beforeText)|\($0.afterText)"
        }
        guard previewSignature == freshSignature, prepared.changedCount > 0 else {
            Alertinator.shared.alert(
                title: "プレビュー後に状態が変わったため中止しました",
                body: "差分がプレビューと一致しません。最初から試して、新しい差分プレビューを確認してください。")
            refreshTick += 1
            return
        }
        // 適用前スナップショット（専用ファイル＋読回照合）。
        // mgWriteDetailed 側でも PreApplyGestalt.plist へ保存され、
        // 読回検証失敗時は自動ロールバックされる。
        let snapshotName = payload.kind == .shutter
            ? "ShutterPreApplyGestalt.plist" : "RegionPreApplyGestalt.plist"
        let snapshotURL = URL.documentsDirectory.appendingPathComponent(snapshotName)
        do {
            try liveBytes.write(to: snapshotURL, options: .atomic)
            mgExcludeFromCloudBackup(snapshotURL)
            guard (try? Data(contentsOf: snapshotURL)) == liveBytes else {
                throw NSError(domain: "Erosion.CameraShutter", code: 1,
                              userInfo: [NSLocalizedDescriptionKey: "スナップショットの読回照合に失敗しました"])
            }
        } catch {
            Alertinator.shared.alert(
                title: "スナップショットを保存できないため中止しました",
                body: error.localizedDescription)
            return
        }
        Task {
            _ = await wq.grantAccessAsync(
                path: MGURL.fsGestaltURL.deletingLastPathComponent().path)
            await MainActor.run {
                do {
                    let data = try PropertyListSerialization.data(
                        fromPropertyList: prepared.candidate,
                        format: .binary, options: 0)
                    let res = mgWriteDetailed(data)
                    guard res.0 else {
                        throw NSError(domain: "Erosion.CameraShutter", code: 2,
                                      userInfo: [NSLocalizedDescriptionKey: res.1])
                    }
                    guard verifyReadback(kind: payload.kind,
                                         enabled: payload.enabled, live: live) else {
                        let rollback = mgWriteDetailed(liveBytes)
                        throw NSError(
                            domain: "Erosion.CameraShutter", code: 3,
                            userInfo: [NSLocalizedDescriptionKey:
                                rollback.0
                                ? "読回検証に失敗したため、適用前スナップショットへ戻しました。再起動しないで状態を確認してください"
                                : "読回検証に失敗し、スナップショットへの復旧も失敗しました（\(rollback.1)）。再起動せず、下の純正復元／キャッシュ再構築の導線を確認してください"])
                    }
                    syncStagedDictToLive()
                    Haptic.shared.play(.soft)
                    refreshTick += 1
                    Alertinator.shared.alert(
                        title: "\(payload.kind.title)を書き込み、読回検証しました",
                        body: "反映には冷再起動（電源オフ→オン）が必要です。再起動後は消音モードで撮影してシャッター音、Siri AI、アクティベーション状態を確認してください。異常時は該当トグルを OFF にして冷再起動、それでも戻らなければ下の純正復元／キャッシュ再構築で戻してください。前回アクティベーションロックに飛ばされリカバリーモード強制復元が必要になった。バックアップ必須。再発の可能性あり。")
                } catch {
                    refreshTick += 1
                    Alertinator.shared.alert(
                        title: "\(payload.kind.title)の書き込みに失敗しました",
                        body: error.localizedDescription)
                }
            }
        }
    }

    private func verifyReadback(kind: Kind, enabled: Bool, live: NSDictionary) -> Bool {
        guard let fresh = PendingApply.liveDict() else { return false }
        switch kind {
        case .shutter:
            let stateOK = MGShutterExperiment.isEnabled(live: fresh) == enabled
                || (!enabled
                    && MGShutterExperiment.currentValues(live: fresh) != nil
                    && MGShutterExperiment.prepare(live: fresh, enabled: false).0?.changedCount == 0)
            return stateOK
                && mgPlistValuesEqual(live["CacheExtra"], fresh["CacheExtra"])
        case .region:
            let liveExtra = live["CacheExtra"] as? NSDictionary ?? NSDictionary()
            let freshExtra = fresh["CacheExtra"] as? NSDictionary ?? NSDictionary()
            let stateOK = true
            let otherKeys = Set((liveExtra.allKeys + freshExtra.allKeys)
                .compactMap { $0 as? String })
                .subtracting(MGGestaltXRegion.regionKeys)
            let othersUnchanged = otherKeys.allSatisfy {
                mgPlistValuesEqual(liveExtra[$0], freshExtra[$0])
            }
            return stateOK && othersUnchanged
                && mgPlistValuesEqual(live["CacheData"], fresh["CacheData"])
        }
    }

    /// 適用成功後、ステージングを実機状態へ同期する（適用前に
    /// 未適用0件を確認済みなので、他人の未適用変更は消えない）。
    private func syncStagedDictToLive() {
        guard let fresh = PendingApply.liveDict(),
              let data = try? PropertyListSerialization.data(
                fromPropertyList: fresh, format: .binary, options: 0),
              let mutable = (try? PropertyListSerialization.propertyList(
                from: data, options: [.mutableContainersAndLeaves],
                format: nil)) as? NSMutableDictionary else { return }
        store.mgCurrentDict = mutable
    }

    private func promptFactoryRestore() {
        Alertinator.shared.alert(
            title: "純正へ復元しますか？",
            body: "純正バックアップを検証してから書き戻します。シャッター音・地域も純正へ戻ります。検証に失敗した場合は書き込まず、「クリアしてキャッシュを再構築」への導線を表示します。",
            actionLabel: "純正へ復元",
            action: {
                switch mgExecuteFactoryRestore(alsoResetConfigAndKeypad: false) {
                case .restoredSuccessfully(let details):
                    syncStagedDictToLive()
                    Haptic.shared.play(.soft)
                    refreshTick += 1
                    Alertinator.shared.alert(
                        title: "純正へ復元し、検証しました",
                        body: details,
                        actionLabel: "今すぐ Respring",
                        action: { mgr.shouldRespring = true }
                    )
                case .blockedNeedsCleanRebuild(let title, let reason):
                    Alertinator.shared.alert(
                        title: title,
                        body: reason,
                        actionLabel: "クリアしてキャッシュを再構築",
                        action: {
                            switch mgExecuteCleanCacheRebuild() {
                            case .success:
                                Alertinator.shared.alert(
                                    title: "再構築の準備ができました",
                                    body: "アプリを終了し、電源を切ってから入れ直してください（冷再起動）。",
                                    showCancel: false,
                                    actionLabel: "終了して手動再起動",
                                    action: { exitinator() }
                                )
                            case .failure(let err):
                                Alertinator.shared.alert(title: "再構築に失敗しました", body: err.localizedDescription)
                            }
                        }
                    )
                case .failed(let reason):
                    Alertinator.shared.alert(title: "純正への復元に失敗しました", body: reason)
                }
            }
        )
    }
}
