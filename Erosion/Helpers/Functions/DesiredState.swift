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
    if (candidate["CacheData"] as? Data) != (baseline["CacheData"] as? Data) {
        return nil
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
