//
//  FeatureCatalogView.swift
//  Erosion
//
//  Misaka26 / Nugget 機能カタログ（日本語版 1.1.0 で追加）。
//
//  方針:
//  - Misaka26 はソース非公開・ライセンスなし、Nugget は AGPL-3.0 で
//    partial restore / BookRestore 経路が iOS 27 でデータ損失警告のため、
//    どちらもコードは写さず、公開されているキー・パスという事実だけを
//    仕様参照して自前実装している。
//  - 分類1（MobileGestalt）: GestaltStore のステージングに乗り、
//    差分プレビュー → 変更前スナップショット → 原位書き込み →
//    読回検証 → 失敗時自動ロールバック（mgWriteDetailed）を通る。
//  - 分類2（コンテナ系）: 専用画面（ステータスバー編集、
//    コンテナ系テンプレート、PosterBoard、液態ガラスとMetal HUD、
//    任意ファイル置換）へ誘導する。各画面が自前のバックアップを持つ。
//  - 分類3（利用不可）: できるふりをせず、理由を表示して無効化する。
//  - 純正 OriginalGestalt バックアップには一切触れない。
//    ワンタップ復元と「クリアしてキャッシュを再構築」→冷再起動の
//    導線は既存実装（mgExecuteFactoryRestore /
//    mgExecuteCleanCacheRebuild）をそのまま使う。
//

import SwiftUI
import Combine
import UIKit

struct FeatureCatalogView: View {
    @EnvironmentObject private var mgr: ErosionManager
    @StateObject private var store = GestaltStore.shared

    @State private var hasWriteAccess = false
    @State private var isGrantingAccess = false
    @State private var grantNote = "MobileGestalt へのアクセスを確認中です"
    @State private var baselineDict: NSDictionary = [:]
    @State private var hasLoaded = false
    @State private var diffPayload: CatalogDiffPayload? = nil

    /// 危険項目（地域・機種偽装、内部系）の明示的な解錠。
    /// 既定は OFF。ON にしても各項目の警告は残る。
    @AppStorage("catalogDangerUnlock") private var dangerUnlock = false
    @AppStorage("catalogDeviceNameEnabled") private var deviceNameEnabled = false
    @AppStorage("catalogDeviceName") private var deviceName = ""
    @State private var spoofProductType = ""
    @State private var ogProductType = ""
    /// Dynamic Island 強め（画面サブタイプ偽装）。危険項目解錠時のみ。
    @AppStorage("catalogDynamicIslandStrong") private var dynamicIslandStrong = false
    /// Dynamic Island 位置調整実験（2.1.1）: 画面サブタイプ選択。
    /// 0=標準（純正サブタイプのまま）。それ以外は iPhone 系サブタイプ偽装。
    @AppStorage("catalogDynamicIslandSubtype") private var dynamicIslandSubtype = 0
    @State private var ogArtworkSubtype = 0
    @State private var currentArtworkSubtype = 0
    @State private var ogDeviceName = ""
    /// 地域選択（1.2.0）。空文字 = 変更しない、"__original__" = 純正へ戻す、
    /// それ以外は国コード（LL / J / CH など）。明示選択＋危険項目解錠時のみ
    /// 候補へ反映し、日本版ガードもその場合だけ通す。
    @State private var selectedRegionCode = ""
    @State private var pendingRegionCode: String?
    @State private var showRegionConfirm = false
    /// 実験版 2.2.7: シャッター音単独実験の確認フロー状態。
    /// トグル操作では書き込まず、危険項目解錠→確認1→差分プレビュー
    /// （3スロットのみ）→確認2→スナップショット→書き込みの順。
    @State private var shutterPreparedPayload: ShutterDiffPayload? = nil
    @State private var shutterDiffPayload: ShutterDiffPayload? = nil
    @State private var showShutterConfirm1 = false
    @State private var showShutterConfirm2 = false
    @State private var shutterRefreshTick = 0

    private static let regionCountries: [(name: String, code: String)] = [
        ("アメリカ", "LL"), ("日本", "J"), ("中国", "CH"), ("香港", "ZP"),
        ("台湾", "TA"), ("韓国", "KH"), ("イギリス", "B"), ("ドイツ", "D"),
        ("フランス", "FN"), ("カナダ", "C"), ("オーストラリア", "X"),
        ("シンガポール", "ZA"), ("インド", "HN"), ("ベトナム", "VN"),
        ("アラブ首長国連邦", "AE"),
    ]

    private struct CatalogDiffPayload: Identifiable {
        let id = UUID()
        let diffs: [MGDiffItem]
        let candidate: NSMutableDictionary
    }

    private struct ShutterDiffPayload: Identifiable {
        let id = UUID()
        let enabled: Bool
        let diffs: [MGDiffItem]
        let changedCount: Int
    }

    private var isPadDevice: Bool { machineName().contains("iPad") }
    private var originalRegionCode: String {
        (store.originalCacheExtraValue(forKey: MGKey.regionCode) as? String) ?? ""
    }
    private var originalRegionSysconfig: String {
        (store.originalCacheExtraValue(forKey: MGKey.regionSysconfig) as? String) ?? ""
    }
    private var isJapanModel: Bool {
        originalRegionCode == "J" || originalRegionSysconfig == "J/A"
    }

    var body: some View {
        List {
            statusSection
            safetySection
            misakaSection
            nuggetGestaltSection
            containerSection
            unavailableSection
            guardSection
        }
        .navigationTitle("Misaka26／Nugget 機能")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("適用") { prepareApply() }
                    .fontWeight(.semibold)
                    .disabled(!hasWriteAccess || !hasLoaded)
            }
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
                                Text("変更後：\(item.afterText)")
                                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                            }
                            .padding(.vertical, 4)
                        }
                    } header: {
                        Text("キー値の変更が全\(payload.diffs.count)件")
                    } footer: {
                        Text("「確認して書き込む」を押すと、現在のキャッシュを変更前スナップショットとして保存し、原位書き込みと読回検証を行います。検証に失敗した場合は自動で変更前の状態へ戻します。純正バックアップは上書きしません。")
                    }
                }
                .navigationTitle("変更の差分プレビュー")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("キャンセル") { diffPayload = nil }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("確認して書き込む") {
                            let candidate = payload.candidate
                            diffPayload = nil
                            commit(candidate)
                        }
                        .fontWeight(.semibold)
                    }
                }
            }
        }
        .alert("地域を変更しますか？", isPresented: $showRegionConfirm) {
            Button("キャンセル", role: .cancel) { pendingRegionCode = nil }
            Button("変更する", role: .destructive) {
                if let pendingRegionCode {
                    selectedRegionCode = pendingRegionCode
                }
                pendingRegionCode = nil
            }
        } message: {
            Text("日本版（J／A）で地域を海外版へ変更すると、Siri AI が旧 Apple Intelligence 表示に落ちた実例があります。規制モデルは変更しません。異常時は「純正へ戻す」かワンタップ復元／キャッシュ再構築で戻してください。反映には冷再起動（電源オフ→オン）が必要です。")
        }
        .alert("シャッター音実験を適用しますか？（確認 1／2）",
               isPresented: $showShutterConfirm1) {
            Button("キャンセル", role: .cancel) { shutterPreparedPayload = nil }
            Button("差分プレビューを見る", role: .destructive) {
                shutterDiffPayload = shutterPreparedPayload
                shutterPreparedPayload = nil
            }
        } message: {
            Text("\(MGShutterExperiment.riskText)。\n\n書き換えるのはシャッター音3スロットだけです（DeviceSupportsRegionalCameraShutterRelaxation=true / KeyboardMutePreservesRegionalShutterClickBehavior=false / 同 LegacyDevices=false。OFF の場合は純正バックアップの3スロット値へ戻します）。CacheExtra・地域（RegionCode）・規制モデル・Supervised Mode には触れません。他の未適用変更と同時適用はしません。")
        }
        .sheet(item: $shutterDiffPayload) { payload in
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
                        Text("シャッター音3スロットのみ（全3件・変更\(payload.changedCount)件）")
                    } footer: {
                        Text("この3スロット以外の差分が混ざった場合は、書き込み直前の中央ガードで中止します。「最終確認へ進む」のあと、もう一度確認してから、適用前スナップショット保存→原位書き込み→読回検証の順で書きます。検証に失敗した場合は自動で変更前へ戻します。希望状態プロファイルへは保存せず、自動再適用もしません。")
                    }
                }
                .navigationTitle("シャッター音の差分プレビュー")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("キャンセル") { shutterDiffPayload = nil }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("最終確認へ進む") {
                            shutterPreparedPayload = payload
                            shutterDiffPayload = nil
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                                showShutterConfirm2 = true
                            }
                        }
                        .fontWeight(.semibold)
                    }
                }
            }
        }
        .alert("本当に書き込みますか？（確認 2／2）",
               isPresented: $showShutterConfirm2) {
            Button("キャンセル", role: .cancel) { shutterPreparedPayload = nil }
            Button("スナップショットを取って書き込む", role: .destructive) {
                if let payload = shutterPreparedPayload {
                    shutterPreparedPayload = nil
                    commitShutter(payload)
                }
            }
        } message: {
            Text("\(MGShutterExperiment.riskText)。\n\n適用直前に実機状態を読み直し、差分がプレビューと一致し、他の未適用変更が無い場合だけ書きます。異常時はこの画面の「ワンタップで純正へ復元」か「クリアしてキャッシュを再構築」→冷再起動で戻してください。")
        }
        .onAppear { loadIfNeeded() }
    }

    // MARK: - 状態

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
            .padding(.vertical, 2)

            LabeledContent("端末", value: machineName())
            LabeledContent("システム", value: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)（\(buildNumber())）")
            LabeledContent("経路", value: isSplorkRouteActive() ? "hotd0g（Splork）" : "worse_query")
            if !originalRegionCode.isEmpty || !originalRegionSysconfig.isEmpty {
                LabeledContent("純正の地域", value: "\(originalRegionCode) / \(originalRegionSysconfig)")
            }
            LabeledContent("純正バックアップ", value: fm.fileExists(atPath: MGURL.savedGestaltURL.path) ? "保存済み（上書きしません）" : "未保存（初回読み込み時に保存）")
        } header: {
            HeaderLabel("状態", symbol: "info.circle")
        } footer: {
            Text("対象は iPad Pro 11インチ（M5）・iPadOS 27.3 Beta 1 です。OS を上げると worse_query 経路が使えなくなる場合があります。署名で App Group が剥がれた場合は書き込み不可と理由を表示し、落ちることはありません。KSign＋khoindvn 企業証明書では「証明書 Bundle ID を使う」設定が推奨です。最悪の場合は AppNextStore 署名を使ってください。")
        }
    }

    private var safetySection: some View {
        Section {
            Button {
                promptFactoryRestore()
            } label: {
                Label("ワンタップで純正へ復元", systemImage: "arrow.counterclockwise.shield.fill")
            }
            .disabled(!hasWriteAccess)

            Button(role: .destructive) {
                Alertinator.shared.alert(
                    title: "クリアしてキャッシュを再構築しますか？",
                    body: "システムの MobileGestalt キャッシュを削除し、次回の冷再起動（電源オフ→オン）でハードウェアから純正状態を再生成します。Respring では不十分です。純正バックアップはアーカイブへ退避され、汚染されません。",
                    actionLabel: "再構築を準備する",
                    action: {
                        switch mgExecuteCleanCacheRebuild() {
                        case .success:
                            Alertinator.shared.alert(
                                title: "再構築の準備ができました",
                                body: "アプリを終了し、電源を切ってから入れ直してください（冷再起動）。起動後に Siri AI などの表示が純正に戻っているか確認してください。",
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

            NavigationLink(destination: GestaltView()) {
                Label("MobileGestalt 詳細画面（既存の全トグル）", systemImage: "slider.horizontal.3")
            }
            NavigationLink(destination: CustomKeyView()) {
                Label("カスタムキー編集", systemImage: "pencil")
            }
        } header: {
            HeaderLabel("安全装置", symbol: "shield.lefthalf.filled")
        } footer: {
            Text("変更はすべて差分プレビューで確認してから書き込みます。変更前スナップショットを保存し、読回検証に失敗したら自動ロールバックします。")
        }
    }

    // MARK: - Misaka26（分類1を中心に全件）

    private var misakaSection: some View {
        Section {
            // TrollPad: iPhone 専用。iPad では無効化し、既に ON の場合だけ OFF を許可する。
            PlainToggle(
                "TrollPad（マルチタスク）",
                subtitle: isPadDevice
                    ? "利用不可：iPhone 専用機能です。iPad では idiom 偽装になり Face ID／Wi-Fi 破損の危険があります"
                    : "利用不可：iOS 26 以降ではブートループの危険があるため無効化しています",
                infoType: .warning,
                infoTitle: "TrollPad について",
                infoMessage: "TrollPad は iPhone で iPadOS のマルチタスク界面を出す機能です。iPad では純正でマルチタスクが使えるため不要で、機種種別の偽装は Face ID や Wi-Fi を壊す危険があります。既に有効化されている場合だけ、ここで無効化できます。",
                isOn: store.mgTrollPadBinding()
            )
            .disabled(!store.mgTrollPadBinding().wrappedValue)

            PlainToggle("PWM 調光の有効化", subtitle: "設定に PWM 調光の項目を表示します。実効性は実機確認が必要です",
                        isOn: store.mgKeyBinding([MGKey.pwm]))
            PlainToggle("SRD モード（研究用界面）", subtitle: "界面フラグのみです。本物の SRD（ヒューズ焼き込み個体）の権限は得られません",
                        infoType: .warning, infoTitle: "SRD モードについて",
                        infoMessage: "ResearchFuse フラグを立てるだけです。セキュリティ研究用デバイスの entitlement や権限は得られません。表示が変わるだけの場合があります。",
                        isOn: store.mgKeyBinding([MGKey.srd]))

            PlainToggle("M／Pro チップ向けゲームのインストール許可",
                        subtitle: "利用不可：キーが公開されていません。M5 は元々対象側のため、この端末では不要です",
                        isOn: .constant(false))
                .disabled(true)

            VStack(alignment: .leading, spacing: 8) {
                PlainToggle("Dynamic Island・標準（実験）",
                            subtitle: "DeviceSupportsDynamicIsland フラグのみを有効化します（安全側）。実機確認済み（標準）：iPad Pro M5 / iPadOS 27.3 Beta 1 で島が表示されました。ただし横向きでは画面上端中央に細いピル状で半分切れたように表示され、希望位置（横=インカメラの下に収まる／縦=トップボタン面中央）とは一致していません",
                            infoType: .warning, infoTitle: "Dynamic Island について",
                            infoMessage: "非対応機種で島を描かせる公開手法は、対応フラグに加えて画面サブタイプ（ArtworkDeviceSubType）を iPhone 14 Pro 系（2556 等）へ偽装する形です。位置は Gestalt キーでは指定できず、SpringBoard が画面の向きに応じて自動で置きます。希望位置（横向き=インカメラの下、縦向き=トップボタン側の面の真ん中）と一致するかは実機未確認で、ずれる可能性があります。",
                            isOn: store.mgKeyBinding([MGKey.island]))
                Picker("Dynamic Island・位置調整（実験・危険）", selection: $dynamicIslandSubtype) {
                    Text("標準（純正サブタイプ・上端中央に半分切れて表示）").tag(0)
                    Text("2556（iPhone 14 Pro）").tag(2556)
                    Text("2796（iPhone 14 Pro Max）").tag(2796)
                    Text("2976（iPhone 15 Pro Max）").tag(2976)
                    Text("2622（iPhone 16 Pro）").tag(2622)
                    Text("2868（iPhone 16 Pro Max）").tag(2868)
                    Text("2736（iPhone Air）").tag(2736)
                }
                .disabled(!dangerUnlock)
                Text(dangerUnlock
                     ? "位置調整実験：画面サブタイプ（ArtworkDeviceSubType）を iPhone 系へ偽装します。島の描画位置・大きさはサブタイプと SpringBoard の自動配置で決まり、座標を直接指定するキーは公開仕様にありません。希望位置（横=インカメラの下／縦=トップボタン面中央）に収まるかは実機未確認です。表示崩れ・レイアウト崩壊・ブートループの危険があります。異常時は標準へ戻して適用→冷再起動、またはワンタップ復元／キャッシュ再構築で戻してください"
                     : "ガード中：下の「危険項目の解錠」を ON にした場合のみ位置調整（画面サブタイプ偽装）を変更できます")
                    .font(.caption)
                    .foregroundStyle(.orange)
                Text("診断：DeviceSupportsDynamicIsland=\(store.isEnabled([MGKey.island]) ? "true" : "false") / 画面サブタイプ 現在=\(currentArtworkSubtype) 純正=\(ogArtworkSubtype) / 位置調整=\(dynamicIslandSubtype == 0 ? "標準" : "\(dynamicIslandSubtype)")")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
                Button {
                    UIPasteboard.general.string = "Gestalt+ Dynamic Island 診断\nDeviceSupportsDynamicIsland: \(store.isEnabled([MGKey.island]))\nArtworkDeviceSubType 現在: \(currentArtworkSubtype) 純正: \(ogArtworkSubtype)\n位置調整サブタイプ選択: \(dynamicIslandSubtype)"
                    Haptic.shared.notify(.success)
                } label: {
                    Label("Dynamic Island 診断をコピー", systemImage: "doc.on.doc")
                        .font(.caption)
                }
                Text("試し方：標準で島は出ますが横向きでは上端中央に半分切れて表示されます（実機確認済み）。位置調整は危険項目を解錠してサブタイプを1つ選び→適用→冷再起動→音楽／タイマーで横向き・縦向き両方の位置をスクショ確認。合わなければ別のサブタイプか標準へ戻してください。結果と診断コピーを送ってください")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            PlainToggle("80％充電上限", subtitle: "設定に充電上限の項目を表示します（純正対応端末では表示のみ）",
                        isOn: store.mgKeyBinding([MGKey.chargeLim]))
            PlainToggle("起動音", subtitle: "電源投入時の起動音を有効化します",
                        isOn: store.mgKeyBinding([MGKey.bootChime]))
            PlainToggle("Stage Manager（ステージマネージャ）", subtitle: "M5 iPad は純正対応です。OFF 方向は実験的で、適用後は再起動してください",
                        isOn: store.mgKeyBinding([MGKey.stageMgr]))

            shutterMuteRow

            PlainToggle("常時表示（AoD）", subtitle: "iPad は常時表示非対応パネル前提です。設定行が出ても実表示は保証されず、焼き付き・電池消費の注意が必要です",
                        infoType: .warning, infoTitle: "常時表示について",
                        infoMessage: "DeviceSupportsAlwaysOnDisplay と DeviceSupportsAlwaysOnTime を有効化します。iPad Pro M5 のパネルと電源管理が常時表示前提ではないため、表示されない・電池を大きく消費する可能性があります。実機確認が必要です。",
                        isOn: store.mgKeyBinding([MGKey.AOD, MGKey.AOTime]))
            PlainToggle("AoD Vibrancy（常時表示の鮮やかさ）", subtitle: "常時表示が有効な場合のみ意味を持ちます",
                        isOn: store.mgKeyBinding([MGKey.AODVibrancy]))
                .disabled(!store.isEnabled([MGKey.AOD]))

            PlainToggle("Apple Pencil 設定の表示", subtitle: "M5 iPad は純正表示済みです",
                        isOn: store.mgKeyBinding([MGKey.appPencil]))
            PlainToggle("アクションボタン設定の表示", subtitle: "iPhone 専用ハードウェアです。iPad では設定画面の表示のみで、物理ボタンはありません",
                        isOn: store.mgKeyBinding([MGKey.actButton]))
            internalStorageRow
            unavailableRow("Clock UI（ロック画面時計アニメーション）",
                           reason: "利用不可：Feature Flags（/var/preferences/FeatureFlags）経路で、worse_query／hotd0g の認可範囲外です")
            PlainToggle("衝突 SOS（Crash SOS）", subtitle: "iPhone のセンサー前提です。iPad では設定表示のみの可能性が高く、実効性はありません",
                        isOn: store.mgKeyBinding([MGKey.crashDet]))
            PlainToggle("タップでスリープ解除", subtitle: "iPad は純正対応です（iPhone SE 向け機能）",
                        isOn: store.mgKeyBinding([MGKey.tapToWake]))
            appleIntelligenceRow
            unavailableRow("横向き Face ID",
                           reason: "利用不可：キーが公開されていません。iPad は横向き Face ID に純正対応しています")
            unavailableRow("旧写真 UI",
                           reason: "利用不可：iOS 18 ベータ期の Feature Flags 機能で、iPadOS 27.3 では使えません")
            ipadAppsRow
            developerModeRow
            PlainToggle("Camera Control 設定の表示", subtitle: "iPhone 16 以降専用ハードウェアです。iPad では設定画面の表示のみです",
                        isOn: store.mgKeyBinding([MGKey.camButton, MGKey.grapPefr]))
            sleepApneaRow
            unavailableRow("Find My Friend（KH／A）",
                           reason: "利用不可：キーが公開されておらず、韓国版への地域偽装とみられます。日本版での地域・規制モデル偽装は Siri AI が旧表示に落ちた実例があるため実装しません")
            unavailableRow("通話録音の挨拶無効化",
                           reason: "利用不可：Misaka26 自体が未実装（今後の機能）で、iPad は通話録音の対象外です")
            NavigationLink(destination: OperationsView()) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("カスタムパス編集")
                    Text("到達可能なコンテナ範囲内の任意ファイル置換画面へ移動します。範囲外の任意パス書き込みは利用不可です")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            HeaderLabel("Misaka26 機能", symbol: "wand.and.stars")
        } footer: {
            Text("Misaka26 はソース非公開・ライセンスなしのため、コードは写さず公開キーだけを仕様参照して自前実装しています。トグルはステージング編集で、右上の「適用」→差分確認で初めて書き込みます。")
        }
    }

    /// 実験版 2.2.7: シャッター音無効化は他と完全に分離した単独
    /// トグル。ステージング（右上の「適用」・一括適用）には乗せず、
    /// 危険項目解錠＋二重確認＋3スロット差分プレビューを経た場合
    /// だけ、その場で単独書き込みする。希望状態へ保存しない。
    private var shutterMuteRow: some View {
        let _ = shutterRefreshTick
        let live = PendingApply.liveDict()
        let enabled = live.flatMap { MGShutterExperiment.isEnabled(live: $0) }
        let binding = Binding<Bool>(
            get: { enabled ?? false },
            set: { newValue in requestShutter(enabled: newValue) }
        )
        return VStack(alignment: .leading, spacing: 8) {
            PlainToggle(
                "シャッター音無効化（実験・単独適用）",
                subtitle: dangerUnlock
                    ? "3スロットだけを単独で書き換えます。右上の「適用」や一括適用には含まれません。\(MGShutterExperiment.riskText)"
                    : "ガード中：下の「危険項目の解錠」を ON にした場合のみ変更できます。\(MGShutterExperiment.riskText)",
                infoType: .warning,
                infoTitle: "シャッター音無効化（実験）について",
                infoMessage: "\(MGShutterExperiment.riskText)。\n\n内容は3スロットだけです。DeviceSupportsRegionalCameraShutterRelaxation=true、KeyboardMutePreservesRegionalShutterClickBehavior=false、同 LegacyDevices=false。OFF は純正バックアップの3スロット値へ戻します。CacheExtra・地域（RegionCode）・規制モデル・Supervised Mode には触れません。掃除・自動再適用・全体書き戻しは全廃したままです。\n\n手順：他の未適用変更を全部片付ける→危険項目を解錠→このトグル→確認1→差分プレビュー（3スロットのみ）→確認2→書き込み→冷再起動（電源オフ→オン）→消音モードで撮影してシャッター音と Siri AI・アクティベーションを確認。異常時は「ワンタップで純正へ復元」か「クリアしてキャッシュを再構築」→冷再起動。効くかどうかは実機未確認で、安全とも断定しません。",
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
                Button {
                    UIPasteboard.general.string =
                        "Gestalt+ シャッター音診断（2.2.7 実験版）\n" +
                        MGShutterExperiment.diagnosticLines(live: live).joined(separator: "\n")
                    Haptic.shared.notify(.success)
                } label: {
                    Label("シャッター音診断をコピー", systemImage: "doc.on.doc")
                        .font(.caption)
                }
            }
            Button {
                promptFactoryRestore()
            } label: {
                Label("純正へ復元（シャッター音も純正へ戻ります）",
                      systemImage: "arrow.counterclockwise.shield")
                    .font(.caption)
            }
            .disabled(!hasWriteAccess)
        }
    }

    /// シャッター音以外の未適用変更があれば理由を返す（単独適用の前提）。
    private func shutterOtherPendingReason() -> String? {
        if PendingApply.statusBarHasPending() {
            return "ステータスバーの未適用変更があります"
        }
        let gestaltDiffs = PendingApply.gestaltPendingDiffs()
        if !gestaltDiffs.isEmpty {
            return "Gestalt の未適用変更が\(gestaltDiffs.count)件あります（\(gestaltDiffs.prefix(5).map { $0.label }.joined(separator: "、"))）"
        }
        if !selectedRegionCode.isEmpty || deviceNameEnabled
            || dynamicIslandSubtype != 0 || dynamicIslandStrong {
            return "地域選択・機種名・Dynamic Island 位置調整の未適用選択があります"
        }
        do {
            let candidate = try buildCandidate()
            let diffs = mgComputeDiff(from: baselineDict, to: candidate)
            if !diffs.isEmpty {
                return "この画面の未適用変更が\(diffs.count)件あります（\(diffs.prefix(5).map { $0.label }.joined(separator: "、"))）"
            }
        } catch {
            return "未適用変更の確認に失敗しました（\(error.localizedDescription)）"
        }
        if let live = PendingApply.liveDict() {
            let reverted = DesiredStateStore.revertedKeys(live: live)
            if !reverted.isEmpty {
                return "希望状態と食い違う（戻っている）項目が\(reverted.count)件あります"
            }
        }
        return nil
    }

    private func requestShutter(enabled: Bool) {
        guard dangerUnlock else {
            Alertinator.shared.alert(
                title: "危険項目の解錠が必要です",
                body: "シャッター音実験は、下の「危険項目の解錠」を ON にした場合のみ変更できます。\(MGShutterExperiment.riskText)。")
            return
        }
        guard hasWriteAccess, hasLoaded else {
            Alertinator.shared.alert(
                title: "書き込みできません",
                body: "MobileGestalt への書き込み認可と読み込みが完了してから試してください。")
            return
        }
        if let reason = shutterOtherPendingReason() {
            Alertinator.shared.alert(
                title: "他の未適用変更があるため中止しました",
                body: "\(reason)。シャッター音は他の希望状態キーと同時適用しません。先に未適用変更を適用するか取り消して、未適用が0件になってから単独で試してください。")
            return
        }
        guard let live = PendingApply.liveDict() else {
            Alertinator.shared.alert(
                title: "実機状態を読めません",
                body: "MobileGestalt を読み直せなかったため中止しました。")
            return
        }
        let (prepared, error) = MGShutterExperiment.prepare(live: live, enabled: enabled)
        guard let prepared else {
            Alertinator.shared.alert(
                title: "シャッター音実験を中止しました",
                body: error ?? "候補を作れませんでした。")
            return
        }
        guard prepared.changedCount > 0 else {
            Alertinator.shared.alert(
                title: "変更はありません",
                body: enabled
                    ? "シャッター音3スロットは既に目標値（true / false / false）です。書き込みません。"
                    : "シャッター音3スロットは既に純正バックアップ値です。書き込みません。")
            return
        }
        shutterPreparedPayload = ShutterDiffPayload(
            enabled: enabled, diffs: prepared.diffs,
            changedCount: prepared.changedCount)
        showShutterConfirm1 = true
    }

    private func commitShutter(_ payload: ShutterDiffPayload) {
        // 適用直前に全前提を再確認する（プレビュー後に状態が
        // 変わっていたら書かない）。
        guard dangerUnlock else {
            Alertinator.shared.alert(
                title: "危険項目の解錠が外れているため中止しました",
                body: "解錠し直して、最初から試してください。")
            return
        }
        if let reason = shutterOtherPendingReason() {
            Alertinator.shared.alert(
                title: "他の未適用変更があるため中止しました",
                body: "\(reason)。シャッター音は単独適用のみです。")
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
        let (prepared, error) = MGShutterExperiment.prepare(
            live: live, enabled: payload.enabled)
        guard let prepared else {
            Alertinator.shared.alert(
                title: "シャッター音実験を中止しました",
                body: error ?? "候補を作れませんでした。")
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
            hasLoaded = false
            loadDict()
            shutterRefreshTick += 1
            return
        }
        // 適用前スナップショット（専用ファイル＋読回照合）。
        // mgWriteDetailed 側でも PreApplyGestalt.plist へ保存され、
        // 読回検証失敗時は自動ロールバックされる。
        let snapshotURL = URL.documentsDirectory
            .appendingPathComponent("ShutterPreApplyGestalt.plist")
        do {
            try liveBytes.write(to: snapshotURL, options: .atomic)
            mgExcludeFromCloudBackup(snapshotURL)
            guard (try? Data(contentsOf: snapshotURL)) == liveBytes else {
                throw NSError(domain: "Erosion.Shutter", code: 1,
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
                        throw NSError(domain: "Erosion.Shutter", code: 2,
                                      userInfo: [NSLocalizedDescriptionKey: res.1])
                    }
                    // 読回検証（mgWriteDetailed のバイト照合に加え、
                    // 3スロット値と他項目不変を再確認する）。
                    guard let fresh = PendingApply.liveDict(),
                          MGShutterExperiment.isEnabled(live: fresh) == payload.enabled
                            || (!payload.enabled
                                && MGShutterExperiment.currentValues(live: fresh) != nil
                                && MGShutterExperiment.prepare(live: fresh, enabled: false).0?.changedCount == 0),
                          mgPlistValuesEqual(live["CacheExtra"], fresh["CacheExtra"]),
                          let liveCache = live["CacheData"] as? Data,
                          let freshCache = fresh["CacheData"] as? Data,
                          liveCache.count == freshCache.count else {
                        // スナップショットへ戻す（3スロットの逆向き
                        // 差分だけなので中央ガードの例外範囲内）。
                        let rollback = mgWriteDetailed(liveBytes)
                        throw NSError(
                            domain: "Erosion.Shutter", code: 3,
                            userInfo: [NSLocalizedDescriptionKey:
                                rollback.0
                                ? "読回検証に失敗したため、適用前スナップショットへ戻しました。再起動しないで状態を確認してください"
                                : "読回検証に失敗し、スナップショットへの復旧も失敗しました（\(rollback.1)）。再起動せず、純正復元／キャッシュ再構築の導線を確認してください"])
                    }
                    Haptic.shared.play(.soft)
                    hasLoaded = false
                    loadDict()
                    shutterRefreshTick += 1
                    Alertinator.shared.alert(
                        title: "シャッター音3スロットを書き込み、読回検証しました",
                        body: "希望状態プロファイルへは保存していません（自動再適用なし）。反映には冷再起動（電源オフ→オン）が必要です。再起動後は消音モードで撮影してシャッター音、Siri AI、アクティベーション状態を確認してください。異常時は「ワンタップで純正へ復元」か「クリアしてキャッシュを再構築」→冷再起動で戻してください。\(MGShutterExperiment.riskText)。")
                } catch {
                    hasLoaded = false
                    loadDict()
                    shutterRefreshTick += 1
                    Alertinator.shared.alert(
                        title: "シャッター音の書き込みに失敗しました",
                        body: error.localizedDescription)
                }
            }
        }
    }

    private var internalStorageRow: some View {
        let binding = store.mgKeyBinding([MGKey.intBuild])
        let locked = !dangerUnlock && !binding.wrappedValue
        return PlainToggle(
            "内部ストレージ表示（Internal Build）",
            subtitle: locked
                ? "ガード中：Apple Intelligence と競合するため、下の「危険項目の解錠」を ON にした場合のみ変更できます"
                : "内部ビルド表示を有効化します。一部端末で問題が起きる報告があります",
            infoType: .warning,
            infoTitle: "内部ストレージ表示について",
            infoMessage: "InternalBuild フラグです。Apple Intelligence のモデル取得や Siri に悪影響が出る報告があるため、既定ではガードしています。異常が出たら即座に OFF にして再起動するか、ワンタップ復元を使ってください。",
            isOn: binding
        )
        .disabled(locked)
    }

    private var appleIntelligenceRow: some View {
        let binding = store.mgKeyBinding(MGKey.appIntellAllKeys)
        return PlainToggle(
            "Apple Intelligence",
            subtitle: isAppleIntellHD()
                ? "M5 iPad は純正対応です。OFF 方向は Siri AI を壊す危険があるため、通常は変更しないでください"
                : "Apple Intelligence 対応フラグです。eligibility 側は到達範囲外のため、表示のみの場合があります",
            infoType: .warning,
            infoTitle: "Apple Intelligence について",
            infoMessage: "DeviceSupportsGenerativeModelSystems などのフラグです。SiriHub の有効化、Audio Intelligence の強開、Personal Translator の誤 OFF、Internal Settings との競合は既存ガードで防いでいます。日本版での地域・規制モデル偽装と組み合わせると Siri AI が旧表示に落ちる実例があります。",
            isOn: binding
        )
        .disabled(isAppleIntellHD() && !dangerUnlock)
        .onChange(of: binding.wrappedValue) { _, newVal in
            if newVal {
                store.mgPullKeys([MGKey.intBuild, MGKey.intInstall])
            }
        }
    }

    private var ipadAppsRow: some View {
        PlainToggle(
            "iPad アプリ対応",
            subtitle: isPadDevice ? "iPhone で iPad アプリを動かす機能です。iPad では実質無関係ですが、値は変更できます" : "iPad アプリの実行を許可します",
            isOn: ipadAppsBinding
        )
    }

    private var ipadAppsBinding: Binding<Bool> {
        Binding(
            get: {
                if let arr = store.cacheExtra[MGKey.ipadApps] as? [NSNumber] {
                    return arr.map { $0.intValue } == [1, 2]
                }
                if let arr = store.cacheExtra[MGKey.ipadApps] as? NSArray {
                    return arr.count == 2
                }
                return false
            },
            set: { enabled in
                store.objectWillChange.send()
                if enabled {
                    store.cacheExtra[MGKey.ipadApps] = [1, 2]
                } else if let ogVal = store.originalCacheExtraValue(forKey: MGKey.ipadApps) {
                    store.cacheExtra[MGKey.ipadApps] = ogVal
                } else {
                    store.cacheExtra[MGKey.ipadApps] = [1]
                }
            }
        )
    }

    private var developerModeRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            PlainToggle(
                "開発者モード（内部インストール）",
                subtitle: dangerUnlock || store.isKeyEnabled(MGKey.intInstall)
                    ? "内部インストール表示を有効化します。Apple Intelligence と競合する場合があります"
                    : "ガード中：Apple Intelligence と競合するため、下の「危険項目の解錠」を ON にした場合のみ変更できます",
                infoType: .warning,
                infoTitle: "開発者モードについて",
                infoMessage: "開発者モード自体は純正の「設定 → プライバシーとセキュリティ → デベロッパモード」で有効化できます。ここで変更するのは apple-internal-install フラグで、内部向け表示系です。Metal HUD はコンテナ系画面で設定できます。",
                isOn: store.mgKeyBinding([MGKey.intInstall])
            )
            .disabled(!dangerUnlock && !store.isKeyEnabled(MGKey.intInstall))
            NavigationLink(destination: GlobalPreferencesView()) {
                Text("Metal HUD の設定画面へ")
                    .font(.subheadline)
            }
        }
    }

    private var sleepApneaRow: some View {
        let rules = [MGSlotRule(key: MGKey.breathingDisturbances, targetValue: true)]
        let canModify = store.canModifySlotRules(rules)
        return PlainToggle(
            "睡眠時無呼吸の通知",
            subtitle: canModify
                ? "Apple Watch／iPhone のヘルス前提です。iPad 単体では実効性が無い場合があります"
                : "利用不可（事故対策で無効化：CacheData スロット書き込み全廃）",
            isOn: store.mgSlotRulesBinding(rules)
        )
        .disabled(!canModify)
    }

    // MARK: - Nugget MobileGestalt 系（分類1）

    private var nuggetGestaltSection: some View {
        Section {
            PlainToggle("壁紙パララックスの無効化", subtitle: "UIParallaxCapability を 0 にします。ホーム画面の視差も止まります",
                        isOn: parallaxBinding)
            PlainToggle("Liquid Glass 低電力描画", subtitle: "液態ガラスの描画負荷を下げます。完全無効化はコンテナ系画面の細部トグルを使ってください",
                        isOn: store.mgKeyBinding([MGKey.liquidGlassLowPower]))
            deviceNameRow
            spoofRow
            carPlayRow
            regionRow
            unavailableRow("iPhone X ジェスチャ",
                           reason: "利用不可：iPhone SE 専用（画面サブタイプ 2436）です。iPad では非表示扱いとし、偽装は行いません")
            unavailableRow("iPhone で iPadOS 有効化",
                           reason: "利用不可：iPhone 専用で、CacheData の直接書換を伴います。iPad では不要かつ純正バックアップ汚染の危険があるため実装しません")
            unavailableRow("EU Enabler",
                           reason: "利用不可：/var/db/os_eligibility と MobileAsset 配下への書き込みが必要で、認可範囲外です。日本版では地域偽装ガードにも抵触します")
            unavailableRow("AI Enabler（eligibility 部分）",
                           reason: "利用不可：/var/db/eligibilityd への書き込みが必要で、認可範囲外です。M5 iPad は純正対応のため不要です。Gestalt フラグ部分は上の Apple Intelligence トグルです")
        } header: {
            HeaderLabel("Nugget 機能（MobileGestalt）", symbol: "gearshape.2")
        } footer: {
            Text("Nugget は AGPL-3.0 で、配送経路（partial restore／BookRestore）は iOS 27 でデータ損失警告のため使いません。キーという事実だけを仕様参照し、自前実装しています。")
        }
    }

    private var parallaxBinding: Binding<Bool> {
        Binding(
            get: {
                if let num = store.cacheExtra[MGKey.parallaxCapability] as? NSNumber {
                    return num.intValue == 0
                }
                return false
            },
            set: { enabled in
                store.objectWillChange.send()
                if enabled {
                    store.cacheExtra[MGKey.parallaxCapability] = 0
                } else {
                    store.restoreOrRemoveKey(MGKey.parallaxCapability)
                }
            }
        )
    }

    private var deviceNameRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("機種名の変更", isOn: $deviceNameEnabled)
            if deviceNameEnabled {
                TextField("表示する機種名（例：iPad Pro 11インチ（M5））", text: $deviceName)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Text("「適用」時に ArtworkTraits と機種名キーへ反映します。空欄のままでは書き込みません。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }


    /// セルラー完全偽装・強めで書く能力キー一式（名前, ハッシュ, 根拠）。
    /// 標準は上の機種偽装ピッカー（ProductType のみ）。強めは
    /// セルラー版 ProductType＋この一式を CacheExtra と解決できる
    /// CacheData スロットの両方へ書く。地域・規制モデルには触れない。
    /// モデム／eSIM ハードは増えないため実際の通信はできない。
    private var cellularStrongKeys: [(name: String, key: String, reason: String)] {
        [
            ("TelephonyCapability", MGKey.telephony, "電話能力の本体判定"),
            ("telephony", MGKey.telephonyKebab, "同キーの kebab-case 問い合わせ名形式"),
            ("CellularTelephonyCapability", MGKey.cellularTelephony, "セルラー電話能力"),
            ("SystemTelephonyOfAnyKindCapability", MGKey.systemTelephonyAnyKind, "何らかの電話機能を持つかの粗い判定"),
            ("CellularDataCapability", MGKey.cellularDataCapability, "セルラーデータ能力（モバイル通信項目の前提候補）"),
            ("cellular-data", MGKey.cellularDataKebab, "同キーの kebab-case 形式"),
            ("HasBaseband", MGKey.hasBaseband, "ベースバンド有無。CellularDataCapability と同義とされる"),
            ("APNCapability", MGKey.apnCapability, "APN 設定能力"),
            ("apn", MGKey.apnKebab, "同キーの kebab-case 形式"),
            ("CellBroadcastCapability", MGKey.cellBroadcast, "緊急速報（セルブロードキャスト）能力"),
            ("cell-broadcast", MGKey.cellBroadcastKebab, "同キーの kebab-case 形式"),
            ("DeviceSupports4G", MGKey.deviceSupports4G, "4G セルラーデータ対応"),
            ("3GVeniceCapability", MGKey.venice3G, "セルラー経由 FaceTime"),
            ("CallerIDCapability", MGKey.callerID, "発信者番号表示能力"),
            ("DeviceSupportsTethering", MGKey.tetheringCapability, "インターネット共有（セルラー版のみの項目）"),
            ("DeviceSupportsTelephonyOverUSB", MGKey.telephonyOverUSB, "USB テレフォニー"),
        ]
    }

    /// 純正 ProductType に対応するセルラー版（同サイズ・同世代）。
    private var cellularProductType: String {
        switch ogProductType {
        case "iPad17,1": return "iPad17,2"
        case "iPad17,3": return "iPad17,4"
        case "iPad16,3": return "iPad16,4"
        case "iPad16,5": return "iPad16,6"
        case "iPad14,3": return "iPad14,4"
        default: return "iPad17,2"
        }
    }

    private var cellularStrongBinding: Binding<Bool> {
        // 対策版 2.2.6: CacheExtra 分のみ。スロット分は事故対策で無効化。
        let keys = cellularStrongKeys.map(\.key)
        let extraBinding = carPlayCacheExtraBinding(keys: keys)
        return Binding(
            get: { extraBinding.wrappedValue && spoofProductType == cellularProductType },
            set: { enabled in
                extraBinding.wrappedValue = enabled
                spoofProductType = enabled ? cellularProductType : ogProductType
            }
        )
    }

    private func cellularDiagnosticLines() -> [String] {
        var lines = ["ProductType: 選択=\(spoofProductType) 純正=\(ogProductType)"]
        for (name, key, _) in cellularStrongKeys {
            let extra = (store.cacheExtra[key] as? NSNumber)?.boolValue
            let og = (store.originalCacheExtraValue(forKey: key) as? NSNumber)?.boolValue
            lines.append("\(name): CacheExtra=\(extra.map { $0 ? "true" : "false" } ?? "なし") 純正=\(og.map { $0 ? "true" : "false" } ?? "なし")")
        }
        let maxGen = store.cacheExtra[MGKey.telephonyMaxGen]
        lines.append("telephony-maximum-generation: \(maxGen.map { "\($0)" } ?? "なし")（診断のみ）")
        return lines
    }

    private var spoofRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("機種偽装", selection: $spoofProductType) {
                Text("純正のまま（\(ogProductType.isEmpty ? machineName() : ogProductType)）").tag(ogProductType)
                Text("iPad Pro 11インチ（M5）iPad17,1").tag("iPad17,1")
                Text("iPad Pro 11インチ（M5・セルラー）iPad17,2").tag("iPad17,2")
                Text("iPad Pro 13インチ（M5）iPad17,3").tag("iPad17,3")
                Text("iPad Pro 13インチ（M5・セルラー）iPad17,4").tag("iPad17,4")
                Text("iPad Pro 11インチ（M4）iPad16,3").tag("iPad16,3")
                Text("iPad Pro 11インチ（M4・セルラー）iPad16,4").tag("iPad16,4")
                Text("iPad Pro 13インチ（M4）iPad16,5").tag("iPad16,5")
                Text("iPad Pro 13インチ（M4・セルラー）iPad16,6").tag("iPad16,6")
                Text("iPad Pro 11インチ（M2）iPad14,3").tag("iPad14,3")
                Text("iPad Pro 11インチ（M2・セルラー）iPad14,4").tag("iPad14,4")
            }
            .disabled(!dangerUnlock)
            Text(dangerUnlock
                 ? "警告：機種偽装は Face ID／Wi-Fi の破損や Siri AI の劣化を招く場合があります。セルラー版（iPad17,2／17,4 等）に偽装してもモデムや eSIM は増えず、モバイル通信は使えません（表示だけ変わる場合があります）。13インチ偽装は画面まわりの不整合も起こり得ます。異常時はワンタップ復元かキャッシュ再構築で戻してください"
                 : "ガード中：Face ID／Wi-Fi 破損の危険があるため、下の「危険項目の解錠」を ON にした場合のみ変更できます")
                .font(.caption)
                .foregroundStyle(.orange)
            PlainToggle(
                "セルラー完全偽装・強め（実験・実機確認済み：モバイル通信項目が出現）",
                subtitle: dangerUnlock
                    ? "実機確認済み（2026-12-31）：iPad Pro M5（Wi-Fi モデル）で強めを適用したら、設定に「モバイル通信」と機内モードが出現し、モバイルデータ通信ページと eSIM 追加の QR コード画面まで開けました。ステータスバー右上にセルラー電波アイコンも出ます。ただし QR 自体は空白で、実際の eSIM 追加・通信はできません（モデム／eSIM の実体が無く、EID 等の実在判定を通らないため）。手順：危険項目を解錠→強め ON→差分確認→適用。内容：\(cellularProductType) への偽装と Telephony／CellularData／HasBaseband／APN／CellBroadcast／4G／テザリング等の能力キー一式（16キー）を CacheExtra にだけ書きます（対策版 2.2.6 でスロット分は事故対策のため無効化しました。そのためモバイル通信項目が出るかどうかは未確定です）。警告：Face ID／Wi-Fi／Siri AI が壊れる場合があります。地域・規制モデルには触れません。OFF→適用で純正へ戻ります。なお 2.1.0 時点では「何も変わらなかった」報告があり、適用経路・再起動条件・マージ不具合等で効いていなかった可能性があります。5G+ 表示はステータスバー編集の通信表示と組み合わせてください（セルラー強め適用済みが前提の手順をステータスバー編集に用意しています）"
                    : "ガード中：下の「危険項目の解錠」を ON にした場合のみ変更できます",
                isOn: cellularStrongBinding
            )
            .disabled(!dangerUnlock)
            ForEach(cellularDiagnosticLines(), id: \.self) { line in
                Text(line)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Button {
                UIPasteboard.general.string = (["Gestalt+ セルラー偽装 診断"] + cellularDiagnosticLines()).joined(separator: "\n")
                Haptic.shared.notify(.success)
            } label: {
                Label("セルラー偽装 診断をコピー", systemImage: "doc.on.doc")
                    .font(.caption)
            }
            Text("実機結果（2026-12-31）：強め適用で「モバイル通信」項目・機内モード・eSIM 追加 QR 画面が出現（QR は空白で eSIM 追加・通信は不可）。対策版ではスロット分を書かないため、同じ結果になるかは未確定です。異常時は強め OFF→適用（またはワンタップ復元）。適用は自己責任、バックアップ必須です")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // CarPlay 関連キーは公開キー一覧で3つだけ:
    // StarkCapability / DeviceSupportsCarPlay2 / DeviceSupportsCarIntegration。
    // DeviceSupportsCarIntegration は non-overrideable と明記されているが、
    // CacheExtra 直接書き込みで通るかは未検証。標準（CacheData スロット）と
    // 強め（スロット＋CacheExtra 3キー）の2段で実機判定できるようにする。
    // 地域・規制モデルには触れない。
    //
    // 2.0.2 実機結果（iPad Pro M5 / iPadOS 27.3 Beta 1）:
    // 標準＋強め両方 ON で設定→一般に CarPlay 項目が出現したが、
    // タップ先ページは空白だった。項目表示の判定（Stark 系）は通っており、
    // ページ描画側（CarPlay 設定バンドル／carkitd）が別の前提
    // （telephony 能力・端末種別・ペアリング済み車両 plist 等）で
    // 空を返している可能性が高い。2.1.0 で強め2として前提候補キーを
    // 追加し、診断も拡張して次の手を切り分けられるようにした。
    private var carPlayCacheExtraKeys: [String] {
        [MGKey.stark, MGKey.carPlay2, MGKey.carIntegration]
    }

    /// 強め2で追加する前提候補キー（名前, ハッシュ, 根拠）。
    /// 全て公開 gestalt_query 一覧にある実在キー。
    private var carPlayStrong2Keys: [(name: String, key: String, reason: String)] {
        [
            ("TelephonyCapability", MGKey.telephony, "電話能力。CarPlay は iPhone 前提で、設定ページが telephony 判定で空を返す可能性"),
            ("CellularTelephonyCapability", MGKey.cellularTelephony, "セルラー電話能力（TelephonyCapability と同義とされる）"),
            ("SystemTelephonyOfAnyKindCapability", MGKey.systemTelephonyAnyKind, "何らかの電話機能を持つかという粗い判定"),
            ("DeviceSupportsTelephonyOverUSB", MGKey.telephonyOverUSB, "有線 CarPlay の通話経路（USB テレフォニー）"),
            ("DeviceSupportsDoNotDisturbWhileDriving", MGKey.doNotDisturbWhileDriving, "運転中の集中モード。CarPlay 設定内の項目で、前提判定に使われる可能性"),
            ("AssistantCapability", MGKey.assistantCapability, "Siri 能力。CarPlay は Siri 前提（Apple 公式も Siri オンを要求）"),
            ("AWDLCapability", MGKey.awdlCapability, "Apple Wireless Direct Link。ワイヤレス CarPlay の発見・接続基盤"),
            ("AirplayMirroringCapability", MGKey.airplayMirroring, "CarPlay の映像伝送は AirPlay 系プロトコル"),
            ("CellularDataCapability", MGKey.cellularDataCapability, "セルラーデータ能力（HasBaseband と同義とされる）。モデムは増えない"),
            ("DeviceSupportsTethering", MGKey.tetheringCapability, "ワイヤレス CarPlay はテザリング類似のネットワーク構成を使う"),
        ]
    }

    private func carPlayCacheExtraBinding(keys: [String]) -> Binding<Bool> {
        Binding(
            get: {
                keys.allSatisfy {
                    (store.cacheExtra[$0] as? NSNumber)?.boolValue == true
                }
            },
            set: { enabled in
                for key in keys {
                    if enabled {
                        store.cacheExtra[key] = true
                    } else if let og = store.originalCacheExtraValue(forKey: key) {
                        store.cacheExtra[key] = og
                    } else {
                        store.cacheExtra.removeObject(forKey: key)
                    }
                }
            }
        )
    }

    private var carPlayStrongBinding: Binding<Bool> {
        carPlayCacheExtraBinding(keys: carPlayCacheExtraKeys)
    }

    // 対策版 2.2.6: CarPlay 強め2 の binding は削除（事故対策で利用不可）。

    private func carPlayDiagnosticLines() -> [String] {
        var lines: [String] = []
        let names = [(MGKey.stark, "StarkCapability"),
                     (MGKey.carPlay2, "DeviceSupportsCarPlay2"),
                     (MGKey.carIntegration, "DeviceSupportsCarIntegration")]
            + carPlayStrong2Keys.map { ($0.key, $0.name) }
        for (key, name) in names {
            let extra = (store.cacheExtra[key] as? NSNumber)?.boolValue
            let og = (store.originalCacheExtraValue(forKey: key) as? NSNumber)?.boolValue
            lines.append("\(name): CacheExtra=\(extra.map { $0 ? "true" : "false" } ?? "なし") 純正=\(og.map { $0 ? "true" : "false" } ?? "なし")")
        }
        // 端末種別系（書き換えはしない。ページ側がここで弾いているかの切り分け用）
        let identityKeys = [(MGKey.deviceClass, "DeviceClass"),
                            (MGKey.prodType, "ProductType"),
                            (MGKey.supportedDeviceFamilies, "SupportedDeviceFamilies")]
        for (key, name) in identityKeys {
            let value = store.cacheExtra[key]
            lines.append("\(name): \(value.map { "\($0)" } ?? "なし")")
        }
        // CarPlay 関連 plist／フォルダの存在確認。
        // 認可範囲外の場合は「確認できず」になるため、無いことの証明にはならない。
        let paths = [
            "/var/mobile/Library/Preferences/com.apple.CarPlay.plist",
            "/var/mobile/Library/Preferences/com.apple.CarPlayApp.plist",
            "/var/mobile/Library/Preferences/com.apple.carplay.internal.plist",
            "/var/mobile/Library/CarPlay",
        ]
        for path in paths {
            let exists = FileManager.default.fileExists(atPath: path)
            lines.append("ファイル \(path): \(exists ? "存在確認" : "確認できず（無い／認可範囲外）")")
        }
        return lines
    }

    private var carPlayRow: some View {
        // 対策版 2.2.6: 標準は CacheExtra 明示キー（Stark＋CarPlay2）のみ。
        // スロット書き込みと強め2は事故対策で無効化。
        return VStack(alignment: .leading, spacing: 8) {
            PlainToggle(
                "CarPlay の強制有効化・標準（実験）",
                subtitle: "StarkCapability と DeviceSupportsCarPlay2 を CacheExtra にだけ書きます（対策版 2.2.6 でスロット書き込みは全廃）。2.0.2 実機では標準＋強めで設定→一般に CarPlay 項目が出現しました（ページは空白）。CacheExtra のみで同じ結果になるかは未確定です",
                isOn: carPlayCacheExtraBinding(keys: [MGKey.stark, MGKey.carPlay2])
            )
            PlainToggle(
                "CarPlay の強制有効化・強め（実験）",
                subtitle: "標準に加えて CacheExtra へ StarkCapability／DeviceSupportsCarPlay2／DeviceSupportsCarIntegration の3キーを直接書きます。DeviceSupportsCarIntegration は公開仕様で上書き不可とされていますが、直接書き込みで通るかは未検証です。地域・規制モデルには触れません。OFF で純正値へ戻ります",
                isOn: carPlayStrongBinding
            )
            Label("CarPlay の強制有効化・強め2：利用不可（事故対策で無効化）",
                  systemImage: "car")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            Text("強め2（Telephony 系10キー＋スロット両書き）は、スロット書き込みを含むため対策版 2.2.6 で無効化しました。")
                .font(.caption)
                .foregroundStyle(.secondary)
            ForEach(carPlayDiagnosticLines(), id: \.self) { line in
                Text(line)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Button {
                UIPasteboard.general.string = (["Gestalt+ CarPlay 診断"] + carPlayDiagnosticLines()).joined(separator: "\n")
                Haptic.shared.notify(.success)
            } label: {
                Label("CarPlay 診断をコピー", systemImage: "doc.on.doc")
                    .font(.caption)
            }
            Text("ゴールは車載機に繋いで映ることです。設定ページは「Error loading Settings Experience Content. pluginDoesNotExist」になる場合があります。これは設定アプリ側の CarPlay プラグインが iPad では登録されていないためで、開けなくても車載機との接続判定（carplayd／Stark 側）は別経路です。プラグイン実体はシステムボリューム側にあり、データ側へファイルを置いて登録する経路は公開仕様に無く、署名・許可リストの壁もあるため移植はできません。")
                .font(.caption)
                .foregroundStyle(.orange)
            Text("適用は自己責任、バックアップ必須です。差分プレビューで想定外のキーが含まれていたら適用しないでください。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var regionRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            PlainToggle(
                "地域制限の解除",
                subtitle: isJapanModel
                    ? "ガード中：日本版（J／A）での地域・規制モデル偽装は Siri AI が旧 Apple Intelligence 表示に落ちた実例があるため、この端末では有効化できません"
                    : "RegionCode と販売地域を変更します。規制モデル偽装を伴う場合は Siri AI 劣化の危険があります",
                infoType: .warning,
                infoTitle: "地域制限の解除について",
                infoMessage: "中国版の制限解除を想定した既存機能です。日本版 iPad Pro M5 では、地域や規制モデルを海外版へ偽装すると Siri AI が旧表示に落ちた実例があるため、ここでは有効化を止めています。シャッター音対策としても地域偽装は使わないでください。",
                isOn: store.mgRegionRestrictionsBinding()
            )
            .disabled(isJapanModel || (!dangerUnlock && !store.mgRegionRestrictionsBinding().wrappedValue))
            regionPicker
        }
    }

    private var regionPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("地域（15か国）", selection: regionSelectionBinding) {
                Text("変更しない（現在のまま）").tag("")
                Text("純正へ戻す（\(originalRegionCode.isEmpty ? "純正値" : originalRegionCode)）").tag("__original__")
                ForEach(Self.regionCountries, id: \.code) { country in
                    Text("\(country.name)（\(country.code)／\(country.code)/A）").tag(country.code)
                }
            }
            .disabled(!dangerUnlock)
            Text(dangerUnlock
                 ? (isJapanModel
                    ? "強い警告：日本版で地域を海外版へ変更すると Siri AI が旧 Apple Intelligence 表示に落ちた実例があります。変更する場合は確認アラートが出ます。RegionCode／RegionInfo／RegionInfoFromSysconfig のみ変更し、規制モデルは触りません。「適用」→差分プレビュー経由でのみ書き込みます"
                    : "RegionCode／RegionInfo／RegionInfoFromSysconfig のみ変更し、規制モデルは触りません。「適用」→差分プレビュー経由でのみ書き込みます")
                 : "ガード中：地域変更は下の「危険項目の解錠」を ON にした場合のみ選択できます")
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }

    private var regionSelectionBinding: Binding<String> {
        Binding(
            get: { selectedRegionCode },
            set: { newValue in
                guard newValue != selectedRegionCode else { return }
                if newValue.isEmpty || newValue == "__original__" {
                    selectedRegionCode = newValue
                    return
                }
                guard dangerUnlock else {
                    Alertinator.shared.alert(
                        title: "危険項目の解錠が必要です",
                        body: "地域変更は、下の「危険項目の解錠」を ON にした場合のみ選択できます。"
                    )
                    return
                }
                if isJapanModel && newValue != originalRegionCode {
                    pendingRegionCode = newValue
                    showRegionConfirm = true
                    return
                }
                selectedRegionCode = newValue
            }
        )
    }

    // MARK: - コンテナ系（分類2）

    private var containerSection: some View {
        Section {
            NavigationLink(destination: PosterBoardView()) {
                catalogLinkLabel("PosterBoard（アニメーション壁紙・記述子）",
                                 "既成パッケージの適用と記述子管理。動画からの新規生成は行いません")
            }
            NavigationLink(destination: StatusBarEditorView()) {
                catalogLinkLabel("ステータスバー編集（VPN 非表示・電波強度）",
                                 "VPN アイコン非表示、Wi-Fi／セルラー電波の本数・数値表示、キャリア名・時刻・電池詳細などを編集します")
            }
            NavigationLink(destination: GlobalPreferencesView()) {
                catalogLinkLabel("SpringBoard／内部オプション・Liquid Glass・Metal HUD",
                                 "到達可能な全体設定ファイルで変更できる項目です。Managed Preferences 専用項目は利用不可として下に明示します")
            }
            NavigationLink(destination: ContainerTemplateView()) {
                catalogLinkLabel("テンプレート（カスタム操作・ファイル編集）",
                                 "プリセット適用と、JSON テンプレートの取り込み・プレビュー・適用・復元ができます")
            }
            NavigationLink(destination: OperationsView()) {
                catalogLinkLabel("任意ファイル置換（カスタムパス）",
                                 "到達可能な範囲内のファイル置換です。変更前バックアップつきです")
            }
        } header: {
            HeaderLabel("Nugget 機能（コンテナ系）", symbol: "folder")
        } footer: {
            Text("各画面は変更前バックアップ・差分確認・失敗時の復元を持ちます。到達できないパスは書き込まず、理由を表示します。")
        }
    }

    private func catalogLinkLabel(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - 利用不可（分類3）

    private var unavailableSection: some View {
        Section {
            unavailableRow("デーモン無効化",
                           reason: "利用不可：/var/db/com.apple.xpc.launchd/disabled.plist（root 所有）への書き込みが必要で、認可範囲外です。OTA・位置情報・Spotlight などの停止は行いません")
            unavailableRow("Feature Flags",
                           reason: "利用不可：/var/preferences/FeatureFlags/Global.plist への書き込みが必要で、認可範囲外です。Clock UI・旧写真 UI・Liquid Glass のフラグ無効化はここに含まれます")
            unavailableRow("SpringBoard オプション（Managed Preferences 専用分）",
                           reason: "利用不可：/var/Managed Preferences 配下への書き込みが必要で、認可範囲外です。到達可能な全体設定で代替できる項目はコンテナ系画面にあります")
            unavailableRow("内部オプション（Managed Preferences 専用分）",
                           reason: "利用不可：アプリ別デバッグ設定など Managed Preferences 配下の項目は認可範囲外です。Metal HUD など到達可能な項目はコンテナ系画面にあります")
            unavailableRow("Liquid Glass 完全無効化（Feature Flags 分）",
                           reason: "利用不可：Feature Flags 経路は認可範囲外です。全体設定の細部トグルと低電力描画で負荷を下げる代替を用意しています")
            unavailableRow("監視モード有効化",
                           reason: "利用不可：個人用端末で監視モードを有効化すると、アクティベーション無限ループ（403）の危険があるため実装しません。残骸の掃除は設定画面（システム配置と監管）の恒久無効化ガード側で行ってください")
            unavailableRow("ロック画面フットノート／解像度変更／OTA 無効化",
                           reason: "利用不可：いずれも Managed Preferences または遮断対象のシステムグループ配下で、認可範囲外です")
        } header: {
            HeaderLabel("利用不可（理由つき）", symbol: "nosign")
        } footer: {
            Text("Nugget では partial restore／BookRestore で書いていた項目です。iPadOS 27.3 Beta 1 の worse_query／hotd0g 認可範囲外のため、できるふりはしません。実機で到達が証明できた項目だけ、将来の版で分類を変更します。")
        }
    }

    private func unavailableRow(_ title: String, reason: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "nosign")
                .foregroundStyle(.secondary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .foregroundStyle(.secondary)
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: - ガード

    private var guardSection: some View {
        Section {
            Toggle("危険項目の解錠", isOn: $dangerUnlock)
            Text("ON にすると、内部ストレージ表示・開発者モード・機種偽装・地域選択・Apple Intelligence・シャッター音無効化（実験・単独適用）の変更が可能になります。SiriHub 有効化、Audio Intelligence の強開、Personal Translator の誤 OFF、Internal Settings と Apple Intelligence の競合、地域変更は解錠＋明示選択＋確認アラートを経た場合のみ可能で、規制モデル偽装は解錠しても既存ガードで防ぎます。")
                .font(.caption)
                .foregroundStyle(.secondary)
            if store.isSiriHubConflictActive() {
                PlainToggle(
                    "SiriHub の競合を修復",
                    subtitle: "iPad で Siri が固まる競合を検出しました。OFF にして適用し、再起動してください",
                    infoType: .warning,
                    infoTitle: "SiriHub について",
                    infoMessage: "SiriHub はホームハブ向けで、iPad で有効化すると Siri が固まる実例があります。ここでは修復（無効化）だけを許可します。",
                    isOn: store.mgSafeSiriHubGuardrailBinding()
                )
            }
            if store.isAdvAppleIntellConflictActive() || store.isPersonalTranslatorAccidentallyDisabled() {
                PlainToggle(
                    "進階 AI フラグの競合を修復",
                    subtitle: "Audio Intelligence の強開、または Personal Translator の誤 OFF を検出しました。OFF にして適用し、再起動してください",
                    infoType: .warning,
                    infoTitle: "進階 AI フラグについて",
                    infoMessage: "Audio Intelligence は純正 OFF、Personal Translator は純正 ON です。逆向きにすると写真のクリーンアップなどが壊れるため、ここでは修復だけを許可します。",
                    isOn: store.mgSafeAdvAppleIntellGuardrailBinding()
                )
            }
        } header: {
            HeaderLabel("危険な組み合わせのガード", symbol: "exclamationmark.triangle")
        }
    }

    // MARK: - 読み込み・適用

    private func loadIfNeeded() {
        if ogProductType.isEmpty {
            ogProductType = currentOriginalMachineName()
            spoofProductType = ogProductType
        }
        guard !hasLoaded, !isGrantingAccess else { return }
        if fm.isWritableFile(atPath: MGURL.fsGestaltURL.path) {
            hasWriteAccess = true
            grantNote = "MobileGestalt へ書き込めます。変更は差分確認後にのみ書き込みます"
            loadDict()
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
            loadDict()
        }
    }

    private func loadDict() {
        guard let data = try? Data(contentsOf: MGURL.fsGestaltURL),
              mgValidatePlistData(data).0 else {
            grantNote = "MobileGestalt を読み込めませんでした。認可状態を確認してください"
            return
        }
        // 純正バックアップが無い場合だけ初回採取する。既存は絶対に上書きしない。
        _ = try? mgEnsureOriginalBackupWithVault(liveData: data)
        guard let baseline = (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? NSDictionary,
              let current = (try? PropertyListSerialization.propertyList(from: data, options: [.mutableContainersAndLeaves], format: nil)) as? NSMutableDictionary else {
            grantNote = "MobileGestalt の解析に失敗しました"
            return
        }
        baselineDict = baseline
        store.mgCurrentDict = current
        MGCacheDataCoordinator.shared.recordBaselineIfNeeded(
            liveDict: current,
            savedOriginalDict: NSDictionary(contentsOf: MGURL.savedGestaltURL)
        )
        if let cacheExtra = current["CacheExtra"] as? NSDictionary,
           let artwork = cacheExtra[MGKey.artwork] as? NSDictionary {
            ogDeviceName = artwork["ArtworkDeviceProductDescription"] as? String ?? ""
            currentArtworkSubtype = (artwork["ArtworkDeviceSubType"] as? NSNumber)?.intValue ?? 0
            if let ogArt = (NSDictionary(contentsOf: MGURL.savedGestaltURL)?["CacheExtra"] as? NSDictionary)?[MGKey.artwork] as? NSDictionary {
                ogArtworkSubtype = (ogArt["ArtworkDeviceSubType"] as? NSNumber)?.intValue ?? currentArtworkSubtype
            } else {
                ogArtworkSubtype = currentArtworkSubtype
            }
            if deviceName.isEmpty { deviceName = ogDeviceName }
            if let prod = cacheExtra[MGKey.prodType] as? String, !prod.isEmpty {
                spoofProductType = prod
            }
        }
        hasLoaded = true
    }

    private func buildCandidate() throws -> NSMutableDictionary {
        let snapshot = try PropertyListSerialization.data(fromPropertyList: store.mgCurrentDict, format: .binary, options: 0)
        guard let candidate = (try? PropertyListSerialization.propertyList(from: snapshot, options: [.mutableContainersAndLeaves], format: nil)) as? NSMutableDictionary,
              let cacheExtra = candidate["CacheExtra"] as? NSMutableDictionary else {
            throw NSError(domain: "Erosion.Catalog", code: 1, userInfo: [NSLocalizedDescriptionKey: "書き込み候補を作成できませんでした"])
        }
        guard let artwork = cacheExtra[MGKey.artwork] as? NSMutableDictionary else {
            throw NSError(domain: "Erosion.Catalog", code: 2, userInfo: [NSLocalizedDescriptionKey: "ArtworkTraits が見つからないため、画面特性を守るために書き込みを中止しました"])
        }

        // 機種名
        if deviceNameEnabled {
            let trimmed = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                throw NSError(domain: "Erosion.Catalog", code: 3, userInfo: [NSLocalizedDescriptionKey: "機種名が空欄です。入力するか、機種名の変更を OFF にしてください"])
            }
            artwork["ArtworkDeviceProductDescription"] = trimmed
            cacheExtra[MGKey.modelNameOuter1] = trimmed
            cacheExtra[MGKey.modelNameOuter2] = trimmed
        }

        // 機種偽装（解錠時のみ。未解錠では純正へ固定する）
        if dangerUnlock, !spoofProductType.isEmpty {
            cacheExtra[MGKey.prodType] = spoofProductType
        } else if !ogProductType.isEmpty {
            cacheExtra[MGKey.prodType] = ogProductType
        }

        // Dynamic Island 位置調整（2.1.1）: 解錠＋サブタイプ選択時のみ
        // 画面サブタイプを iPhone 系（2556 等）へ偽装する。
        // それ以外は純正サブタイプへ固定し、残留させない。
        // 旧「強め」ON が残っている場合は 2556 として扱う。
        let diSubtype = dynamicIslandSubtype != 0 ? dynamicIslandSubtype
            : (dynamicIslandStrong ? 2556 : 0)
        if dangerUnlock, diSubtype != 0 {
            artwork["ArtworkDeviceSubType"] = diSubtype
            cacheExtra[MGKey.island] = true
        } else if ogArtworkSubtype > 0 {
            artwork["ArtworkDeviceSubType"] = ogArtworkSubtype
        }

        // 地域選択（1.2.0）：危険項目解錠＋明示選択時のみ反映する。
        // 変更するのは既存の3キー（RegionCode / RegionInfo /
        // RegionInfoFromSysconfig）だけで、規制モデルは触らない。
        let explicitRegionSelection = dangerUnlock && !selectedRegionCode.isEmpty
        if explicitRegionSelection {
            if selectedRegionCode == "__original__" {
                for key in [MGKey.regionCode, MGKey.regionSysconfig] {
                    if let ogVal = store.originalCacheExtraValue(forKey: key) {
                        cacheExtra[key] = ogVal
                    } else {
                        cacheExtra.removeObject(forKey: key)
                    }
                }
                if let ogInfo = store.originalCacheExtraValue(forKey: MGKey.regionInfo) {
                    cacheExtra[MGKey.regionInfo] = ogInfo
                } else {
                    cacheExtra.removeObject(forKey: MGKey.regionInfo)
                }
            } else {
                // RegionCode は常に設定。RegionInfo 系は端末に既に
                // 存在するキーだけ書き換え、無いキーは追加しない
                // （iOS 27 で無いキーを足すと次回起動時にキャッシュが
                // 再構築されるため。Regitela 方式）。
                cacheExtra[MGKey.regionCode] = selectedRegionCode
                for key in [MGKey.regionInfo, MGKey.regionSysconfig] {
                    if store.originalCacheExtraValue(forKey: key) != nil
                        || store.cacheExtra[key] != nil {
                        cacheExtra[key] = "\(selectedRegionCode)/A"
                    }
                }
            }
        }

        // 日本版ガード: 明示選択＋解錠時以外は、地域・規制モデルを
        // 純正値へ固定し、偽装を候補へ入れない。明示選択時も
        // 規制モデルだけは常に純正値へ固定する。
        if isJapanModel {
            if !explicitRegionSelection {
                for key in [MGKey.regionCode, MGKey.regionSysconfig] {
                    if let ogVal = store.originalCacheExtraValue(forKey: key) {
                        cacheExtra[key] = ogVal
                    }
                }
                cacheExtra.removeObject(forKey: MGKey.regionInfo)
            }
            if let ogReg = store.originalCacheExtraValue(forKey: MGKey.regModelNumber) {
                cacheExtra[MGKey.regModelNumber] = ogReg
            }
        }

        // 対策版 2.2.6: 候補側の掃除（キー除去）は全廃。想定外差分は
        // 書き込み直前の中央ガード（mgSafetyGuard226）で中止する。
        return candidate
    }

    private func prepareApply() {
        do {
            let candidate = try buildCandidate()
            if case .failure(let cacheErr) = MGCacheDataCoordinator.shared.validateTransition(from: baselineDict, to: candidate) {
                throw cacheErr
            }
            let diffs = mgComputeDiff(from: baselineDict, to: candidate)
            guard !diffs.isEmpty else {
                Alertinator.shared.alert(title: "変更はありません", body: "現在の設定とシステムキャッシュが一致しているため、書き込みません。")
                return
            }
            diffPayload = CatalogDiffPayload(diffs: diffs, candidate: candidate)
        } catch {
            Alertinator.shared.alert(title: "差分プレビューを作成できません", body: error.localizedDescription)
        }
    }

    private func commit(_ candidate: NSMutableDictionary) {
        do {
            // 永続化（2.1.1）マージ書き込み: 適用直前に実機状態を読み直し、
            // 自分が変更するキーだけを差し替える。他ツールが書いたキーを
            // 古いスナップショットで上書きしない。
            var toWrite = candidate
            if let liveData = try? Data(contentsOf: MGURL.fsGestaltURL),
               let live = (try? PropertyListSerialization.propertyList(
                    from: liveData, options: [], format: nil)) as? NSDictionary {
                guard let merged = DesiredStateStore.mergeDelta(
                    baseline: baselineDict, candidate: candidate, live: live) else {
                    Alertinator.shared.alert(
                        title: "他の変更と競合しています",
                        body: "画面を開いてから MobileGestalt が他ツール等で変更されたか、CacheData（スロット）の変更が含まれています。安全のため書き込みを中止しました。再読み込みしてから適用し直してください。")
                    hasLoaded = false
                    loadDict()
                    return
                }
                toWrite = merged
            }
            let data = try PropertyListSerialization.data(fromPropertyList: toWrite, format: .binary, options: 0)
            let res = mgWriteDetailed(data)
            guard res.0 else { throw NSError(domain: "Erosion.Catalog", code: 4, userInfo: [NSLocalizedDescriptionKey: res.1]) }
            DesiredStateStore.save(candidate: toWrite)
            Haptic.shared.play(.soft)
            hasLoaded = false
            loadDict()
            Alertinator.shared.alert(
                title: "書き込みと読回検証が完了しました",
                body: "反映には Respring が必要な場合があります。対策版では CacheData（スロット）は変更していません。",
                actionLabel: "今すぐ Respring",
                action: { mgr.shouldRespring = true }
            )
        } catch {
            Alertinator.shared.alert(title: "MobileGestalt への書き込みに失敗しました", body: error.localizedDescription)
        }
    }

    private func promptFactoryRestore() {
        Alertinator.shared.alert(
            title: "純正へ復元しますか？",
            body: "純正バックアップを検証してから書き戻します。検証に失敗した場合は書き込まず、「クリアしてキャッシュを再構築」への導線を表示します。",
            actionLabel: "純正へ復元",
            action: {
                switch mgExecuteFactoryRestore(alsoResetConfigAndKeypad: false) {
                case .restoredSuccessfully(let details):
                    Haptic.shared.play(.soft)
                    hasLoaded = false
                    loadDict()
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
