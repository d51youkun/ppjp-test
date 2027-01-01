//
//  DesiredState.swift
//  Gestalt+ 2.2.8 — 希望状態・再適用・戻り検出・永続化は全廃。
//
//  旧版が保存した希望状態データ（DesiredState.plist）は起動時に
//  破棄するだけ。MobileGestalt 本体へは一切書き込まない。
//  ここに残るのは、希望状態とは無関係なマージ書き込み用ヘルパー
//  （自分の差分キーだけを読み直した実機状態へ差し替える）と、
//  プロファイルの CacheExtra を実機状態へマージするヘルパーのみ。
//

import Foundation

enum LegacyDesiredStateCleanup {
    /// 旧希望状態データを破棄する（ファイル削除のみ・書き込みなし）。
    static func discardIfPresent() {
        let url = URL.documentsDirectory
            .appendingPathComponent("DesiredState.plist")
        try? FileManager.default.removeItem(at: url)
    }
}

/// マージ書き込み用: baseline→candidate の差分だけを、読み直した
/// 現在の実機状態（live）へ適用した候補を返す。
/// CacheData が candidate 側で変更されていたら競合として nil を返す
/// （スロット書き込みは事故対策で全廃）。
func mgMergeDelta(baseline: NSDictionary,
                  candidate: NSDictionary,
                  live: NSDictionary) -> NSMutableDictionary? {
    guard let liveData = try? PropertyListSerialization.data(
            fromPropertyList: live, format: .binary, options: 0),
          let merged = (try? PropertyListSerialization.propertyList(
            from: liveData, options: [.mutableContainersAndLeaves],
            format: nil)) as? NSMutableDictionary,
          let mergedExtra = merged["CacheExtra"] as? NSMutableDictionary else {
        return nil
    }
    let baseExtra = baseline["CacheExtra"] as? NSDictionary ?? NSDictionary()
    let candExtra = candidate["CacheExtra"] as? NSDictionary ?? NSDictionary()
    let allKeys = Set((baseExtra.allKeys + candExtra.allKeys).compactMap { $0 as? String })
    for key in allKeys {
        let baseVal = baseExtra[key]
        let candVal = candExtra[key]
        let changed: Bool
        if baseVal == nil && candVal == nil {
            changed = false
        } else if baseVal == nil || candVal == nil {
            changed = true
        } else {
            changed = !(baseVal as AnyObject).isEqual(candVal as AnyObject)
        }
        guard changed else { continue }
        if let candVal {
            mergedExtra[key] = candVal
        } else {
            mergedExtra.removeObject(forKey: key)
        }
    }
    if let candCache = candidate["CacheData"] as? Data,
       candCache != (baseline["CacheData"] as? Data) {
        // スロット差分バイトだけを live へ移す（全体置換しない）。
        guard var mergedCache = merged["CacheData"] as? Data,
              let baseCache = baseline["CacheData"] as? Data,
              mergedCache.count == candCache.count,
              baseCache.count == candCache.count else { return nil }
        for idx in candCache.indices where candCache[idx] != baseCache[idx] {
            mergedCache[idx] = candCache[idx]
        }
        merged["CacheData"] = mergedCache
    }
    return merged
}

/// プロファイル適用用: プロファイルの CacheExtra を現在の実機状態へ
/// マージした候補を返す（CacheData は実機側を維持）。
/// 希望状態への保存はしない。
func mgMergeProfileCacheExtra(profile: NSDictionary,
                              live: NSDictionary) -> NSMutableDictionary? {
    guard let profileExtra = profile["CacheExtra"] as? NSDictionary,
          let liveData = try? PropertyListSerialization.data(
            fromPropertyList: live, format: .binary, options: 0),
          let candidate = (try? PropertyListSerialization.propertyList(
            from: liveData, options: [.mutableContainersAndLeaves],
            format: nil)) as? NSMutableDictionary,
          let candidateExtra = candidate["CacheExtra"] as? NSMutableDictionary else {
        return nil
    }
    let liveExtra = live["CacheExtra"] as? NSDictionary ?? NSDictionary()
    for key in profileExtra.allKeys {
        guard let k = key as? String else { continue }
        if liveExtra[k] == nil
            || !mgPlistValuesEqual(liveExtra[k], profileExtra[k]) {
            candidateExtra[k] = profileExtra[k]
        }
    }
    return candidate
}

// MARK: - 希望状態・再適用・掃除（2.3.0 直して復活）
//
// 事故を起こさない形:
// - 希望状態は差分キーだけ保存（CacheExtra の変更キーと
//   CacheData の変更オフセットのみ。全体は保存しない）
// - 再適用は差分だけを現在値へ反映。確認ダイアログ必須。
//   自動再適用は既定OFF。ONでも開いた時は検出して知らせるだけ、
//   書き込みは確認後。起動直後に勝手に適用しない。
// - 掃除は自分が追加した平文キー（純正に無い非難読化キー）だけを
//   プレビューで見せてから除去。純正キーは絶対消さない。
//   スロット一括同期はしない。
enum DesiredStateStore {
    static var url: URL {
        URL.documentsDirectory.appendingPathComponent("DesiredDiff.plist")
    }
    static var autoDetectKey: String { "desiredAutoDetectEnabled" }

    static func load() -> NSMutableDictionary {
        if let d = NSMutableDictionary(contentsOf: url) { return d }
        return NSMutableDictionary()
    }

    private static func save(_ dict: NSMutableDictionary) {
        try? (dict as NSDictionary).write(to: url)
        mgExcludeFromCloudBackup(url)
    }

    /// 書き込み成功時に差分キーだけを希望状態へ記録する。
    static func recordDiff(live: NSDictionary, target: NSDictionary) {
        let store = load()
        let extra = (store["CacheExtra"] as? NSMutableDictionary) ?? NSMutableDictionary()
        let removed = (store["RemovedKeys"] as? NSMutableArray) ?? NSMutableArray()
        let slots = (store["SlotOffsets"] as? NSMutableDictionary) ?? NSMutableDictionary()
        let liveExtra = live["CacheExtra"] as? NSDictionary ?? NSDictionary()
        let targetExtra = target["CacheExtra"] as? NSDictionary ?? NSDictionary()
        let keys = Set((liveExtra.allKeys + targetExtra.allKeys).compactMap { $0 as? String })
        for key in keys where !mgPlistValuesEqual(liveExtra[key], targetExtra[key]) {
            if let v = targetExtra[key] {
                extra[key] = v
                removed.remove(key)
            } else {
                extra.removeObject(forKey: key)
                if !removed.contains(key) { removed.add(key) }
            }
        }
        if let liveCache = live["CacheData"] as? Data,
           let targetCache = target["CacheData"] as? Data,
           liveCache.count == targetCache.count {
            for idx in targetCache.indices where liveCache[idx] != targetCache[idx] {
                slots[String(idx)] = NSNumber(value: targetCache[idx])
            }
        }
        store["CacheExtra"] = extra
        store["RemovedKeys"] = removed
        store["SlotOffsets"] = slots
        save(store)
    }

    static func clear() {
        try? FileManager.default.removeItem(at: url)
    }

    /// 現在値と希望状態の差分（戻っている項目）一覧。
    static func revertedLines(live: NSDictionary) -> [String] {
        let store = load()
        var lines: [String] = []
        let liveExtra = live["CacheExtra"] as? NSDictionary ?? NSDictionary()
        if let extra = store["CacheExtra"] as? NSDictionary {
            for key in extra.allKeys.compactMap({ $0 as? String }).sorted()
            where !mgPlistValuesEqual(liveExtra[key], extra[key]) {
                lines.append("・\(key): \(String(describing: liveExtra[key] ?? "なし")) → \(String(describing: extra[key] ?? "なし"))")
            }
        }
        if let removed = store["RemovedKeys"] as? [String] {
            for key in removed.sorted() where liveExtra[key] != nil {
                lines.append("・\(key): 削除予定が戻っています")
            }
        }
        if let slots = store["SlotOffsets"] as? NSDictionary,
           let liveCache = live["CacheData"] as? Data {
            for key in slots.allKeys.compactMap({ $0 as? String }).sorted() {
                guard let idx = Int(key), liveCache.indices.contains(idx),
                      let want = (slots[key] as? NSNumber)?.uint8Value,
                      liveCache[idx] != want else { continue }
                lines.append("・スロット offset \(idx): \(liveCache[idx]) → \(want)")
            }
        }
        return lines
    }

    /// 差分だけを現在値へ反映した候補（全体書き戻ししない）。
    static func candidate(live: NSDictionary) -> NSMutableDictionary? {
        guard let data = try? PropertyListSerialization.data(
                fromPropertyList: live, format: .binary, options: 0),
              let cand = (try? PropertyListSerialization.propertyList(
                from: data, options: [.mutableContainersAndLeaves],
                format: nil)) as? NSMutableDictionary,
              let candExtra = cand["CacheExtra"] as? NSMutableDictionary else {
            return nil
        }
        let store = load()
        if let extra = store["CacheExtra"] as? NSDictionary {
            for key in extra.allKeys {
                guard let k = key as? String else { continue }
                candExtra[k] = extra[k]
            }
        }
        // 純正キーは削除しない
        let factoryExtra = (NSDictionary(contentsOf: MGURL.savedGestaltURL)?["CacheExtra"] as? NSDictionary) ?? NSDictionary()
        if let removed = store["RemovedKeys"] as? [String] {
            for key in removed where factoryExtra[key] == nil {
                candExtra.removeObject(forKey: key)
            }
        }
        if let slots = store["SlotOffsets"] as? NSDictionary,
           var cache = cand["CacheData"] as? Data {
            for key in slots.allKeys.compactMap({ $0 as? String }) {
                guard let idx = Int(key), cache.indices.contains(idx),
                      let want = (slots[key] as? NSNumber)?.uint8Value else { continue }
                cache[idx] = want
            }
            cand["CacheData"] = cache
        }
        return cand
    }

    /// 掃除対象: 純正に無い平文（非難読化）キーだけ。
    static func sweepTargets(live: NSDictionary) -> [String] {
        let liveExtra = live["CacheExtra"] as? NSDictionary ?? NSDictionary()
        let factoryExtra = (NSDictionary(contentsOf: MGURL.savedGestaltURL)?["CacheExtra"] as? NSDictionary) ?? NSDictionary()
        return liveExtra.allKeys.compactMap { $0 as? String }
            .filter { factoryExtra[$0] == nil && !mgIsObfuscatedCacheKey($0) }
            .sorted()
    }

    static func sweepCandidate(live: NSDictionary) -> NSMutableDictionary? {
        guard let cand = candidate(live: live),
              let candExtra = cand["CacheExtra"] as? NSMutableDictionary else { return nil }
        // candidate は希望状態も含むため、掃除専用に現在値から作り直す
        guard let data = try? PropertyListSerialization.data(
                fromPropertyList: live, format: .binary, options: 0),
              let fresh = (try? PropertyListSerialization.propertyList(
                from: data, options: [.mutableContainersAndLeaves],
                format: nil)) as? NSMutableDictionary,
              let freshExtra = fresh["CacheExtra"] as? NSMutableDictionary else { return nil }
        _ = candExtra
        for key in sweepTargets(live: live) {
            freshExtra.removeObject(forKey: key)
        }
        return fresh
    }
}
