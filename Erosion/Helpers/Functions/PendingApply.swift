//
//  PendingApply.swift
//  Gestalt+ 2.2.8 — 一括適用（未適用の変更を溜めて1回で全部適用）
//
//  各タブで変更した内容は「未適用の変更」として溜まり、ホームの
//  一括適用バーから差分プレビュー→確認→マージ書き込みで一括反映する。
//  - Gestalt キー系: GestaltStore のステージング（mgCurrentDict）と
//    実機状態の差分を未適用として数える。
//  - ステータスバー: 設定変更のたびに pending JSON へ保存し、
//    最後に適用した設定（applied JSON）との差分を未適用とする。
//  希望状態への保存・再適用は 2.2.8 で全廃した。
//

import Foundation

enum PendingApply {
    // MARK: - ステータスバー

    static var statusBarPendingURL: URL {
        URL.documentsDirectory.appendingPathComponent("StatusBarArchiveConfig.json")
    }
    static var statusBarAppliedURL: URL {
        URL.documentsDirectory.appendingPathComponent("StatusBarArchiveConfig.applied.json")
    }

    static func saveStatusBarPending(_ config: SBArchiveConfig) {
        if let encoded = try? JSONEncoder().encode(config) {
            try? encoded.write(to: statusBarPendingURL, options: .atomic)
            mgExcludeFromCloudBackup(statusBarPendingURL)
        }
    }

    static func markStatusBarApplied(_ config: SBArchiveConfig) {
        saveStatusBarPending(config)
        if let encoded = try? JSONEncoder().encode(config) {
            try? encoded.write(to: statusBarAppliedURL, options: .atomic)
            mgExcludeFromCloudBackup(statusBarAppliedURL)
        }
    }

    static func statusBarPendingConfig() -> SBArchiveConfig? {
        guard let saved = try? Data(contentsOf: statusBarPendingURL),
              let config = try? JSONDecoder().decode(SBArchiveConfig.self, from: saved) else {
            return nil
        }
        return config
    }

    /// ステータスバーの未適用変更があるか。
    /// applied 記録が無い初回は現在設定を適用済み基準として記録し、0件扱い。
    static func statusBarHasPending() -> Bool {
        guard let pending = statusBarPendingConfig() else { return false }
        guard let appliedData = try? Data(contentsOf: statusBarAppliedURL),
              let applied = try? JSONDecoder().decode(SBArchiveConfig.self, from: appliedData) else {
            markStatusBarApplied(pending)
            return false
        }
        return pending != applied
    }

    static func statusBarPendingSummary() -> String? {
        guard statusBarHasPending(), let config = statusBarPendingConfig() else {
            return nil
        }
        var parts: [String] = []
        if config.networkTypeEnabled {
            parts.append("通信表示=\(StatusBarArchive.networkLabel(forType: config.cellularType))")
        }
        if config.hideVPN { parts.append("VPN非表示") }
        if config.carrierOn { parts.append("キャリア名=\(config.carrier)") }
        if config.gsmOn { parts.append("セルラー電波=\(config.gsmBars)本") }
        if config.wifiOn { parts.append("Wi-Fi電波=\(config.wifiBars)本") }
        if config.batteryOn { parts.append("バッテリー=\(config.battery)%") }
        if config.timeOn { parts.append("時刻=\(config.time)") }
        if parts.isEmpty { parts.append("ステータスバー設定の変更") }
        return "ステータスバー: " + parts.joined(separator: "、")
    }

    /// ステータスバー pending 設定を archive へ書き込む（検証＋読回＋ロールバック）。
    static func applyStatusBar() async -> (Bool, String) {
        guard let config = statusBarPendingConfig() else {
            return (true, "ステータスバー変更なし")
        }
        guard config.hasAnyOverride else {
            markStatusBarApplied(config)
            return (true, "ステータスバー変更なし")
        }
        guard let data = StatusBarArchive.data(from: config) else {
            return (false, "ステータスバー archive を作れませんでした")
        }
        if let problem = StatusBarArchive.validateForSystem(data) {
            return (false, "ステータスバー検証失敗: \(problem)")
        }
        _ = await wq.grantAccessAsync(
            path: "/private/var/mobile/Library/SpringBoard", requireWrite: true)
        let targetURL = URL(fileURLWithPath: StatusBarArchive.path)
        let previous = try? Data(contentsOf: targetURL)
        let res = writeFileAtomically(data, to: targetURL, createIfMissing: true)
        guard res.0 else { return (false, "ステータスバー書き込み失敗: \(res.1)") }
        guard (try? Data(contentsOf: targetURL)) == data else {
            if let previous {
                _ = writeFileAtomically(previous, to: targetURL, createIfMissing: true)
            } else {
                try? FileManager.default.removeItem(at: targetURL)
            }
            return (false, "ステータスバー読回検証失敗のため戻しました")
        }
        markStatusBarApplied(config)
        return (true, "ステータスバーを適用しました（反映には Respring が必要です）")
    }

    // MARK: - Gestalt キー系

    static func liveDict() -> NSDictionary? {
        guard let data = try? Data(contentsOf: MGURL.fsGestaltURL),
              let dict = (try? PropertyListSerialization.propertyList(
                from: data, options: [], format: nil)) as? NSDictionary else {
            return nil
        }
        return dict
    }

    /// 一括適用では触らない地域キー（2.2.9）。地域変更はカメラ音
    /// 無効化タブ／明示選択の単独適用だけ。ステージングが古いと
    /// RegionCode=LL を J へ戻す差分に見えて他機能適用を止めるため、
    /// 現在値を保持し未適用にも数えない。
    static let preservedRegionKeys: Set<String> = [
        MGKey.regionCode, MGKey.regionInfo,
        MGKey.regionSysconfig, MGKey.regModelNumber,
    ]

    /// ステージング中の Gestalt 変更差分（実機状態との比較）。
    static func gestaltPendingDiffs() -> [MGDiffItem] {
        let staged = GestaltStore.shared.mgCurrentDict
        guard staged.count > 0, let live = liveDict() else { return [] }
        return mgComputeDiff(from: live, to: staged).filter {
            !preservedRegionKeys.contains(
                String($0.id.dropFirst("CacheExtra.".count)))
        }
    }

    /// ステージング中の Gestalt 変更をマージ書き込みで適用する。
    static func applyGestalt() async -> (Bool, String) {
        let staged = GestaltStore.shared.mgCurrentDict
        guard staged.count > 0, let live = liveDict() else {
            return (true, "Gestalt 変更なし")
        }
        let diffs = mgComputeDiff(from: live, to: staged)
        guard !diffs.isEmpty else { return (true, "Gestalt 変更なし") }
        // 対策版 2.2.6: 差分キーだけを現在の実機状態へ反映する。
        // CacheData（スロット）は一切触らない。ステージング側で
        // CacheData が変わっていたら中止する。
        guard let liveData = try? PropertyListSerialization.data(
                fromPropertyList: live, format: .binary, options: 0),
              let candidate = (try? PropertyListSerialization.propertyList(
                from: liveData, options: [.mutableContainersAndLeaves],
                format: nil)) as? NSMutableDictionary,
              let candidateExtra = candidate["CacheExtra"] as? NSMutableDictionary,
              let stagedExtra = staged["CacheExtra"] as? NSDictionary else {
            return (false, "Gestalt 候補を作れませんでした")
        }
        if let stagedCache = staged["CacheData"] as? Data,
           stagedCache != (live["CacheData"] as? Data) {
            return (false, "対策版ガード: CacheData（スロット）の変更が含まれているため中止しました。スロット系機能は事故対策で無効化されています。再読み込みしてください")
        }
        let liveExtra = live["CacheExtra"] as? NSDictionary ?? NSDictionary()
        for key in stagedExtra.allKeys {
            guard let k = key as? String,
                  !preservedRegionKeys.contains(k) else { continue }
            if liveExtra[k] == nil
                || !mgPlistValuesEqual(liveExtra[k], stagedExtra[k]) {
                candidateExtra[k] = stagedExtra[k]
            }
        }
        _ = await wq.grantAccessAsync(
            path: MGURL.fsGestaltURL.deletingLastPathComponent().path)
        guard let data = try? PropertyListSerialization.data(
            fromPropertyList: candidate, format: .binary, options: 0) else {
            return (false, "Gestalt 候補を直列化できませんでした")
        }
        let res = mgWriteDetailed(data)
        guard res.0 else { return (false, "Gestalt 書き込み失敗: \(res.1)") }
        if let reloaded = liveDict(),
           let mutable = (try? PropertyListSerialization.propertyList(
                from: PropertyListSerialization.data(
                    fromPropertyList: reloaded, format: .binary, options: 0),
                options: [.mutableContainersAndLeaves], format: nil)) as? NSMutableDictionary {
            GestaltStore.shared.mgCurrentDict = mutable
        }
        return (true, "Gestalt を適用しました（反映には Respring／冷再起動が必要です）")
    }


    // MARK: - 機能カタログ選択（実差分判定 2.2.8）

    /// 機能カタログ側の選択（機種名・Dynamic Island 位置調整）のうち、
    /// 実機の現在値と実際に食い違うものだけを未適用として返す。
    /// 適用済みで現在値と一致する選択は未適用に数えない
    /// （2.2.7 では選択フラグ自体を数えていたため、適用済みでも
    /// カメラ音無効化の単独適用ガードに引っかかっていた）。
    static func catalogSelectionPendingLabels() -> [String] {
        guard let live = liveDict(),
              let extra = live["CacheExtra"] as? NSDictionary else { return [] }
        let defaults = UserDefaults.standard
        var labels: [String] = []
        let artwork = extra[MGKey.artwork] as? NSDictionary

        if defaults.bool(forKey: "catalogDeviceNameEnabled") {
            let name = (defaults.string(forKey: "catalogDeviceName") ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty {
                let current = [
                    artwork?["ArtworkDeviceProductDescription"] as? String,
                    extra[MGKey.modelNameOuter1] as? String,
                    extra[MGKey.modelNameOuter2] as? String,
                ]
                if current.contains(where: { $0 != name }) {
                    labels.append("機種名の変更")
                }
            }
        }

        // Dynamic Island 位置調整は危険項目解錠時のみ候補へ反映される
        // （FeatureCatalogView.buildCandidate と同じ条件）。
        let subtypeSelection = defaults.integer(forKey: "catalogDynamicIslandSubtype")
        let effectiveSubtype = subtypeSelection != 0 ? subtypeSelection
            : (defaults.bool(forKey: "catalogDynamicIslandStrong") ? 2556 : 0)
        if defaults.bool(forKey: "catalogDangerUnlock"), effectiveSubtype != 0 {
            let currentSubtype = (artwork?["ArtworkDeviceSubType"] as? NSNumber)?.intValue ?? 0
            let islandOn = (extra[MGKey.island] as? NSNumber)?.boolValue ?? false
            if currentSubtype != effectiveSubtype || !islandOn {
                labels.append("Dynamic Island 位置調整")
            }
        }
        return labels
    }

    /// 他の未適用選択を全部取り消す（書き込みなし・選択だけ破棄）。
    /// 機能カタログ選択を初期値へ戻し、ステージングを実機状態へ
    /// 同期し、ステータスバー pending を適用済み設定へ戻す。
    /// MobileGestalt 本体には一切触れない。
    static func discardAllPendingSelections() {
        let defaults = UserDefaults.standard
        defaults.set(false, forKey: "catalogDeviceNameEnabled")
        defaults.set(0, forKey: "catalogDynamicIslandSubtype")
        defaults.set(false, forKey: "catalogDynamicIslandStrong")
        if let live = liveDict(),
           let data = try? PropertyListSerialization.data(
               fromPropertyList: live, format: .binary, options: 0),
           let mutable = (try? PropertyListSerialization.propertyList(
               from: data, options: [.mutableContainersAndLeaves],
               format: nil)) as? NSMutableDictionary {
            GestaltStore.shared.mgCurrentDict = mutable
        }
        if let appliedData = try? Data(contentsOf: statusBarAppliedURL) {
            try? appliedData.write(to: statusBarPendingURL, options: .atomic)
            mgExcludeFromCloudBackup(statusBarPendingURL)
        } else if let pending = statusBarPendingConfig() {
            markStatusBarApplied(pending)
        }
    }

    // MARK: - 合計

    /// ホームの未適用件数も実差分判定に統一する（2.2.8）。
    /// 
    static func pendingCount() -> Int {
        gestaltPendingDiffs().count
            + catalogSelectionPendingLabels().count
            + (statusBarHasPending() ? 1 : 0)
    }

    static func pendingSummaryLines() -> [String] {
        var lines = gestaltPendingDiffs().prefix(20).map {
            "・Gestalt \($0.label): \($0.beforeText) → \($0.afterText)"
        }
        for label in catalogSelectionPendingLabels() {
            lines.append("・機能カタログ選択: \(label)（実機の現在値と食い違い）")
        }
        if let sb = statusBarPendingSummary() {
            lines.append("・\(sb)")
        }
        return lines
    }
}
