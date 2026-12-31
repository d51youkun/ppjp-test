//
//  DesiredState.swift
//  Gestalt+ 2.1.1 — 永続化（希望状態プロファイル＋マージ書き込み）
//
//  背景: Gestalt 編集ツールが2つあると、片方で適用→もう片方で
//  Respring/再起動したときに編集が戻ってしまうことがある。
//  原因候補: 他ツールが MobileGestalt 全体を古いスナップショットで
//  上書きする／キャッシュ再構築で CacheExtra が消える。
//
//  対策:
//  1. マージ書き込み: 適用直前に現在の MobileGestalt を読み直し、
//     自分が変更するキー（baseline→candidate の差分）だけを
//     現在の実機状態へ差し替えて書く。他ツールが書いたキーを
//     古いスナップショットで上書きしない。
//  2. 希望状態プロファイル: Gestalt+ で最後に適用した状態を保存し、
//     起動時に実機状態と比較して「戻っている項目」を検出、
//     ワンタップ再適用できるようにする。
//  常駐デーモンは脱獄なしでは不可能なため、「アプリを開いたときに
//  直す」形であることを画面に明記する。
//

import Foundation

enum DesiredStateStore {
    static var fileURL: URL {
        URL.documentsDirectory.appendingPathComponent("DesiredState.plist")
    }

    /// 最後に Gestalt+ で適用した MobileGestalt 全体を希望状態として保存する。
    static func save(candidate: NSDictionary) {
        guard let raw = try? PropertyListSerialization.data(
            fromPropertyList: candidate, format: .binary, options: 0) else { return }
        // 掃除対象キーを希望状態に残すと「戻っている」判定が永久に
        // 消えず自動再適用が毎回走るため、保存時にも同じ掃除をする。
        let data = mgSanitizedForRebootPersistence(raw)
        try? data.write(to: fileURL, options: .atomic)
        mgExcludeFromCloudBackup(fileURL)
    }

    static func load() -> NSDictionary? {
        guard let data = try? Data(contentsOf: fileURL),
              let dict = try? PropertyListSerialization.propertyList(
                from: data, options: [], format: nil) as? NSDictionary else {
            return nil
        }
        return dict
    }

    static var hasDesiredState: Bool { load() != nil }

    /// 希望状態の CacheExtra のうち、現在の実機状態と食い違うキー一覧。
    /// 他ツール／キャッシュ再構築で戻された項目の検出に使う。
    static func revertedKeys(live: NSDictionary) -> [String] {
        guard let desired = load(),
              let desiredExtra = desired["CacheExtra"] as? NSDictionary else {
            return []
        }
        let liveExtra = live["CacheExtra"] as? NSDictionary ?? NSDictionary()
        var reverted: [String] = []
        for key in desiredExtra.allKeys {
            guard let k = key as? String else { continue }
            let want = desiredExtra[k]
            let now = liveExtra[k]
            if now == nil || !(now as AnyObject).isEqual(want as AnyObject) {
                reverted.append(k)
            }
        }
        return reverted.sorted()
    }

    /// 希望状態の CacheData（スロット）と実機が食い違うか（2.2.3）。
    /// 純正再起動でキャッシュが再構築されるとスロットも戻るため、
    /// CacheExtra だけでなくこちらも戻り検出の対象にする。
    static func cacheDataReverted(live: NSDictionary) -> Bool {
        guard let desired = load(),
              let desiredCache = desired["CacheData"] as? Data,
              let liveCache = live["CacheData"] as? Data,
              desiredCache.count == liveCache.count else {
            return false
        }
        return desiredCache != liveCache
    }

    /// 現在の実機状態へ希望状態の CacheExtra をマージした候補を作る。
    /// includeCacheData=true（再起動後の再適用）では希望状態の
    /// CacheData スロットも戻す。書き込み時の validateTransition が
    /// 許可オフセット外の差分を弾くため、元々 Gestalt+ で書いた
    /// スロット差分だけが通る。プロファイル適用では従来どおり
    /// 実機 CacheData を維持する。
    static func mergedCandidate(live: NSDictionary,
                                includeCacheData: Bool = false) -> NSMutableDictionary? {
        guard let desired = load(),
              let desiredExtra = desired["CacheExtra"] as? NSDictionary,
              let liveData = try? PropertyListSerialization.data(
                fromPropertyList: live, format: .binary, options: 0),
              let candidate = (try? PropertyListSerialization.propertyList(
                from: liveData, options: [.mutableContainersAndLeaves],
                format: nil)) as? NSMutableDictionary,
              let candidateExtra = candidate["CacheExtra"] as? NSMutableDictionary else {
            return nil
        }
        for key in desiredExtra.allKeys {
            guard let k = key as? String else { continue }
            candidateExtra[k] = desiredExtra[k]
        }
        if includeCacheData,
           let desiredCache = desired["CacheData"] as? Data,
           let liveCache = live["CacheData"] as? Data,
           desiredCache.count == liveCache.count {
            candidate["CacheData"] = desiredCache
        }
        return candidate
    }

    /// マージ書き込み用: baseline→candidate の差分だけを、読み直した
    /// 現在の実機状態（live）へ適用した候補を返す。
    /// CacheData が candidate 側で変更されていて、かつ live 側も
    /// baseline から変わっている場合は競合として nil を返す
    /// （呼び出し側で再読み込みを促す）。
    static func mergeDelta(baseline: NSDictionary,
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
        // CacheData（バイナリスロット）: candidate が変更していて
        // live も baseline から変わっていたら競合。live が baseline と
        // 同じなら candidate の CacheData を採用する。
        let baseCache = baseline["CacheData"] as? Data
        let candCache = candidate["CacheData"] as? Data
        let liveCache = live["CacheData"] as? Data
        if candCache != baseCache {
            if liveCache != baseCache {
                return nil
            }
            if let candCache {
                merged["CacheData"] = candCache
            }
        }
        return merged
    }

    /// ステータスバー希望状態（保存済み設定）に対して archive が
    /// 消えている／項目が無い場合に true。
    static func statusBarReverted() -> Bool {
        let configURL = URL.documentsDirectory
            .appendingPathComponent("StatusBarArchiveConfig.json")
        guard let saved = try? Data(contentsOf: configURL),
              let config = try? JSONDecoder().decode(SBArchiveConfig.self, from: saved),
              config.hasAnyOverride else {
            return false
        }
        return !FileManager.default.fileExists(atPath: StatusBarArchive.path)
    }
}
