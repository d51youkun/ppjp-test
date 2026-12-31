// Gestalt+ 2.0.2: iOS 27+ StatusBarOverrides.archive 対応のため、
// huami1314/Facet (GPL-3.0) の実装を取り込み・適応したもの。
// SPDX-License-Identifier: GPL-3.0-only
//
//  StatusBarArchive.swift
//  iOS 27+ ``StatusBarOverrides.archive`` writer.
//
//  Starting with iOS 27 SpringBoard reads an NSKeyedArchiver binary plist from
//  /var/mobile/Library/SpringBoard/StatusBarOverrides.archive via
//  SBSystemStatusStatusBarOverridesArchiver, storing an
//  _SBSystemStatusStatusBarOverridesArchiveRecord whose statusBarData is a full
//  STStatusBarData (cellular, clock, battery, Wi-Fi, back navigation).
//
//  The archive must be a *binary* plist: the same graph as XML unarchives the
//  strings fine but SpringBoard normalises its numeric fields to 0.
//
//  Layout and defaults follow iOS 27 SystemStatus.framework & GoldensHQ/GoldenNugget.
//

import Foundation
import Darwin


/// iOS 27+ archive 形式で上書きできる項目（Facet の StatusBarConfig 相当）。
struct SBArchiveConfig: Equatable, Codable {
    var carrierOn = false; var carrier = ""
    var carrierBadgeOn = false; var carrierBadge = ""
    var cellularType = 10
    // 通信表示（5G 等）変更（2.1.1）。cellularEntry の type フィールドが
    // 通信種別表示を決める（Facet 公開実装の対応表で確認:
    // 0=なし 1=1x 2=GPRS 3=EDGE 4=3G 5=4G 6=LTE 7=5GE 8=LTE-A 9=LTE+
    // 10=5G 11=5G+ 12=5G UW 13=5G UC 14=衛星 15=5GA）。
    // 98=圏外（type 0＋キャリア名「圏外」＋電波0本）、
    // 99=カスタム文字列（suffixString へ実験的に書く）。
    // 旧保存JSONとの互換のため Optional（欠落時は nil=変更なし）。
    var networkTypeOn: Bool?
    var networkCustomText: String?
    // 表示方式（2.2.1）。2.2.0 実機報告「5g+とか使えん」: iPad Wi-Fi
    // モデルでは cellularEntry の type 部分だけでは描画されない。
    // 0=標準（type のみ） 1=キャリア名併記（iPad向け・既定）
    // 2=全部入り（キャリア名＋suffix＋バッジ＋第2キャリアにも併記）
    // 3=全部入り＋Wi-Fi非表示＋パンくず併記（2.2.3。セルラー強め
    //   適用済みでも「5G+」文字が出ない実機結果への追加の組み合わせ:
    //   Wi-Fi アイコン表示中は通信種別文字の枠が抑えられる可能性と、
    //   左側のパンくず文字列枠へ併記する経路を同時に試す）。
    // nil（旧保存JSON）は 1 として扱う。
    var networkDisplayMode: Int?
    var secondaryCarrierOn = false; var secondaryCarrier = ""
    var secondaryCarrierBadgeOn = false; var secondaryCarrierBadge = ""
    var timeOn = false; var time = ""
    var batteryOn = false; var battery = 100
    var gsmOn = false; var gsmBars = 4
    var secondaryGsmOn = false; var secondaryGsmBars = 4
    var wifiOn = false; var wifiBars = 3
    var breadcrumbOn = false; var breadcrumb = ""
    var hideVPN = false; var hideLocation = false; var hideRotationLock = false
    var hideAlarm = false; var hideRingerSilence = false; var hideQuietMode = false
    var hideBluetooth = false
    // プライバシーインジケーター非表示の実験（2.1.0）。
    // 公開実装（Facet）の STStatusBarData 項目一覧にマイク／カメラ／
    // 画面収録の entry は無く、点は SpringBoard の
    // SBSensorActivityDataProvider / SBRecordingIndicatorManager が
    // 別経路で描くため、効かない可能性が高い。候補 entry 名で
    // 無効化 entry を書いて実機判定できるようにする。
    var hideMicrophone = false; var hideCamera = false; var hideScreenRecording = false
    var hasAnyOverride: Bool {
        carrierOn || carrierBadgeOn || secondaryCarrierOn || secondaryCarrierBadgeOn ||
        timeOn || batteryOn || gsmOn || secondaryGsmOn || wifiOn || breadcrumbOn ||
        hideVPN || hideLocation || hideRotationLock || hideAlarm ||
        hideRingerSilence || hideQuietMode || hideBluetooth ||
        hideMicrophone || hideCamera || hideScreenRecording ||
        (networkTypeOn ?? false)
    }
    var networkTypeEnabled: Bool { networkTypeOn ?? false }
    var networkMode: Int { networkDisplayMode ?? 1 }
}

enum StatusBarArchive {
    /// cellularEntry type 値 → 通信表示ラベル（Facet 公開実装の対応表）。
    static func networkLabel(forType type: Int) -> String {
        switch type {
        case 0: return "なし"
        case 1: return "1x"
        case 2: return "GPRS"
        case 3: return "EDGE"
        case 4: return "3G"
        case 5: return "4G"
        case 6: return "LTE"
        case 7: return "5GE"
        case 8: return "LTE-A"
        case 9: return "LTE+"
        case 10: return "5G"
        case 11: return "5G+"
        case 12: return "5G UW"
        case 13: return "5G UC"
        case 14: return "衛星"
        case 15: return "5GA"
        case 98: return "圏外"
        case 99: return "カスタム"
        default: return "不明（\(type)）"
        }
    }

    static let path = "/private/var/mobile/Library/SpringBoard/StatusBarOverrides.archive"

    private static let cellularChain = [
        "STStatusBarDataCellularEntry",
        "STStatusBarDataNetworkEntry",
        "STStatusBarDataIntegerEntry",
        "STStatusBarDataEntry",
        "NSObject",
    ]

    private static let wifiChain = [
        "STStatusBarDataWifiEntry",
        "STStatusBarDataNetworkEntry",
        "STStatusBarDataIntegerEntry",
        "STStatusBarDataEntry",
        "NSObject",
    ]

    private static let batteryChain = [
        "STStatusBarDataBatteryEntry",
        "STStatusBarDataEntry",
        "NSObject",
    ]

    private static let stringChain = [
        "STStatusBarDataStringEntry",
        "STStatusBarDataEntry",
        "NSObject",
    ]

    private static let entryChain = [
        "STStatusBarDataEntry",
        "NSObject",
    ]

    private static let boolEntryChain = [
        "STStatusBarDataBoolEntry",
        "STStatusBarDataEntry",
        "NSObject",
    ]

    private static let locationChain = [
        "STStatusBarDataLocationEntry",
        "STStatusBarDataEntry",
        "NSObject",
    ]

    private static let quietModeChain = [
        "STStatusBarDataQuietModeEntry",
        "STStatusBarDataBoolImageEntry",
        "STStatusBarDataImageEntry",
        "STStatusBarDataEntry",
        "NSObject",
    ]

    private static let bluetoothChain = [
        "STStatusBarDataBluetoothEntry",
        "STStatusBarDataEntry",
        "NSObject",
    ]

    private static func classDef(_ name: String, _ chain: [String]) -> BPValue {
        .dict([
            ("$classname", .string(name)),
            ("$classes", .array(chain.map { .string($0) })),
        ])
    }

    /// Builds the binary archive from a full `SBArchiveConfig`.
    static func data(from config: SBArchiveConfig) -> Data? {
        var objects: [BPValue] = [.string("$null")]
        func add(_ value: BPValue) -> Int {
            objects.append(value)
            return objects.count - 1
        }

        var dataPairs: [(String, BPValue)] = []
        var rootPairs: [(String, BPValue)] = []
        let rootIndex = add(.dict([]))
        let dataIndex = add(.dict([]))
        rootPairs.append(("statusBarData", .uid(dataIndex)))

        var classCache: [String: Int] = [:]
        func classUID(_ name: String, _ chain: [String]) -> BPValue {
            if let existing = classCache[name] { return .uid(existing) }
            let idx = add(classDef(name, chain))
            classCache[name] = idx
            return .uid(idx)
        }

        func addCellular(_ carrier: String?, badge: String? = nil, bars: Int?, type: Int = 0, suffix: String? = nil) -> Int {
            let clamped = max(0, min(5, bars ?? 4))
            let clampedType = max(0, min(15, type))
            let textRef: BPValue
            if let carrier {
                textRef = .uid(add(.string(String(carrier.prefix(64)))))
            } else {
                textRef = .uid(0)
            }
            let suffixRef: BPValue
            if let suffix, !suffix.isEmpty {
                suffixRef = .uid(add(.string(String(suffix.prefix(64)))))
            } else {
                suffixRef = .uid(0)
            }
            let badgeRef: BPValue
            if let badge, !badge.isEmpty {
                badgeRef = .uid(add(.string(String(badge.prefix(64)))))
            } else {
                badgeRef = .uid(0)
            }
            let pairs: [(String, BPValue)] = [
                ("badgeString", badgeRef),
                ("callForwardingEnabled", .bool(false)),
                ("crossfadeString", textRef),
                ("displayRawValue", .int(0)),
                ("displayValue", .int(clamped)),
                ("enabled", .bool(true)),
                ("isBootstrapCellular", .bool(false)),
                ("lowDataModeActive", .bool(false)),
                ("numberSharingState", .int(0)),
                ("rawValue", .int(clamped)),
                ("showsSOSWhenDisabled", .bool(false)),
                ("sosAvailable", .bool(false)),
                ("status", .int(5)),
                ("string", textRef),
                ("suffixString", suffixRef),
                ("type", .int(clampedType)),
                ("wifiCallingEnabled", .bool(false)),
                ("$class", classUID("STStatusBarDataCellularEntry", cellularChain)),
            ]
            return add(.dict(pairs))
        }

        func addStringEntry(_ text: String) -> Int {
            let textIndex = add(.string(String(text.prefix(64))))
            let pairs: [(String, BPValue)] = [
                ("enabled", .bool(true)),
                ("stringValue", .uid(textIndex)),
                ("$class", classUID("STStatusBarDataStringEntry", stringChain)),
            ]
            return add(.dict(pairs))
        }

        func addBattery(_ percent: Int) -> Int {
            let clamped = max(0, min(100, percent))
            let pairs: [(String, BPValue)] = [
                ("capacity", .int(clamped)),
                ("detailString", .uid(0)),
                ("enabled", .bool(true)),
                ("prominentlyShowsDetailString", .int(0)),
                ("saverModeActive", .int(0)),
                ("state", .int(0)),
                ("$class", classUID("STStatusBarDataBatteryEntry", batteryChain)),
            ]
            return add(.dict(pairs))
        }

        func addWifi(_ bars: Int) -> Int {
            let clamped = max(0, min(3, bars))
            let pairs: [(String, BPValue)] = [
                ("displayRawValue", .int(0)),
                ("displayValue", .int(clamped)),
                ("enabled", .bool(true)),
                ("lowDataModeActive", .bool(false)),
                ("rawValue", .int(clamped)),
                ("status", .int(5)),
                ("string", .uid(0)),
                ("type", .int(0)),
                ("$class", classUID("STStatusBarDataWifiEntry", wifiChain)),
            ]
            return add(.dict(pairs))
        }

        func addDisabledEntry() -> Int {
            let pairs: [(String, BPValue)] = [
                ("enabled", .bool(false)),
                ("$class", classUID("STStatusBarDataEntry", entryChain)),
            ]
            return add(.dict(pairs))
        }

        func addDisabledBoolEntry() -> Int {
            let pairs: [(String, BPValue)] = [
                ("boolValue", .bool(false)),
                ("enabled", .bool(false)),
                ("$class", classUID("STStatusBarDataBoolEntry", boolEntryChain)),
            ]
            return add(.dict(pairs))
        }

        func addDisabledLocationEntry() -> Int {
            let pairs: [(String, BPValue)] = [
                ("enabled", .bool(false)),
                ("type", .int(0)),
                ("$class", classUID("STStatusBarDataLocationEntry", locationChain)),
            ]
            return add(.dict(pairs))
        }

        func addDisabledQuietModeEntry() -> Int {
            let pairs: [(String, BPValue)] = [
                ("boolValue", .bool(false)),
                ("enabled", .bool(false)),
                ("focusName", .uid(0)),
                ("imageName", .uid(0)),
                ("$class", classUID("STStatusBarDataQuietModeEntry", quietModeChain)),
            ]
            return add(.dict(pairs))
        }

        func addDisabledBluetoothEntry() -> Int {
            let pairs: [(String, BPValue)] = [
                ("batteryEntry", .uid(0)),
                ("enabled", .bool(false)),
                ("state", .int(0)),
                ("$class", classUID("STStatusBarDataBluetoothEntry", bluetoothChain)),
            ]
            return add(.dict(pairs))
        }

        // 通信表示だけ ON でも cellularEntry 自体を書く。Wi-Fi モデル
        // （セルラーなし）でも表示を成立させるため、キャリア名・電波本数が
        // 未指定なら電波4本の entry として書く（実機表示は未確認）。
        let hasPrimaryCellular = (config.carrierOn && !config.carrier.isEmpty) || config.gsmOn || config.carrierBadgeOn || config.networkTypeEnabled
        if hasPrimaryCellular {
            var name = config.carrierOn ? config.carrier : nil
            var badge = config.carrierBadgeOn ? config.carrierBadge : nil
            var bars = config.gsmOn ? config.gsmBars : nil
            var type = config.cellularType
            var suffix: String? = nil
            if config.networkTypeEnabled {
                if bars == nil { bars = 4 }
                let label = type == 99
                    ? (config.networkCustomText ?? "")
                    : networkLabel(forType: type)
                if type == 98 { // 圏外
                    type = 0
                    if name == nil || name?.isEmpty == true { name = "圏外" }
                    bars = 0
                } else if type == 99 { // カスタム文字列（実験）
                    type = 0
                    suffix = config.networkCustomText
                }
                // 2.2.1 代替表示ルート: type 部分が描画されない iPad でも
                // 文字列系 entry（実際に表示されるキャリア名）へ併記して見せる。
                if config.networkMode >= 1, !label.isEmpty, type != 98 {
                    if let current = name, !current.isEmpty {
                        if !current.contains(label) { name = "\(current) \(label)" }
                    } else {
                        name = label
                    }
                    if suffix == nil { suffix = label }
                }
                if config.networkMode >= 2, !label.isEmpty,
                   badge == nil || badge?.isEmpty == true {
                    badge = label
                }
                if name == nil { name = "" }
            }
            dataPairs.append(("cellularEntry", .uid(addCellular(name, badge: badge, bars: bars, type: type, suffix: suffix))))
        }
        let mode2Secondary = config.networkTypeEnabled && config.networkMode >= 2
            && config.cellularType != 98
        if (config.secondaryCarrierOn && !config.secondaryCarrier.isEmpty) || config.secondaryGsmOn || config.secondaryCarrierBadgeOn || mode2Secondary {
            var name = config.secondaryCarrierOn ? config.secondaryCarrier : nil
            var badge = config.secondaryCarrierBadgeOn ? config.secondaryCarrierBadge : nil
            var bars = config.secondaryGsmOn ? config.secondaryGsmBars : nil
            var secondaryType = hasPrimaryCellular ? 0 : config.cellularType
            var secondarySuffix: String? = nil
            if mode2Secondary {
                let label = config.cellularType == 99
                    ? (config.networkCustomText ?? "")
                    : networkLabel(forType: config.cellularType)
                if !label.isEmpty {
                    if name == nil || name?.isEmpty == true { name = label }
                    else if !(name?.contains(label) ?? false) { name = "\(name ?? "") \(label)" }
                    if badge == nil || badge?.isEmpty == true { badge = label }
                    secondarySuffix = label
                    secondaryType = config.cellularType == 99 ? 0 : config.cellularType
                    if bars == nil { bars = 4 }
                }
            }
            dataPairs.append(("secondaryCellularEntry", .uid(addCellular(name, badge: badge, bars: bars, type: secondaryType, suffix: secondarySuffix))))
        }
        if config.timeOn && !config.time.isEmpty {
            let entryIdx = addStringEntry(config.time)
            dataPairs.append(("timeEntry", .uid(entryIdx)))
            dataPairs.append(("shortTimeEntry", .uid(entryIdx)))
        }
        if config.batteryOn {
            dataPairs.append(("mainBatteryEntry", .uid(addBattery(config.battery))))
        }
        if config.wifiOn {
            dataPairs.append(("wifiEntry", .uid(addWifi(config.wifiBars))))
        } else if config.networkTypeEnabled && config.networkMode >= 3
                    && config.cellularType != 98 {
            // 表示方式3: Wi-Fi アイコンを明示的に無効化して、通信種別
            // 文字の描画枠が Wi-Fi 表示に抑えられていないか切り分ける。
            let pairs: [(String, BPValue)] = [
                ("displayRawValue", .int(0)),
                ("displayValue", .int(0)),
                ("enabled", .bool(false)),
                ("lowDataModeActive", .bool(false)),
                ("rawValue", .int(0)),
                ("status", .int(0)),
                ("string", .uid(0)),
                ("type", .int(0)),
                ("$class", classUID("STStatusBarDataWifiEntry", wifiChain)),
            ]
            dataPairs.append(("wifiEntry", .uid(add(.dict(pairs)))))
        }
        if config.breadcrumbOn && !config.breadcrumb.isEmpty {
            dataPairs.append(("backNavigationEntry", .uid(addStringEntry(config.breadcrumb))))
        } else if config.networkTypeEnabled && config.networkMode >= 3
                    && config.cellularType != 98 {
            // 表示方式3: 左側のパンくず文字列枠へも通信表示を併記する。
            let label = config.cellularType == 99
                ? (config.networkCustomText ?? "")
                : networkLabel(forType: config.cellularType)
            if !label.isEmpty {
                dataPairs.append(("backNavigationEntry", .uid(addStringEntry(label))))
            }
        }
        if config.hideVPN {
            dataPairs.append(("vpnEntry", .uid(addDisabledEntry())))
        }
        if config.hideLocation {
            dataPairs.append(("locationEntry", .uid(addDisabledLocationEntry())))
        }
        if config.hideRotationLock {
            dataPairs.append(("rotationLockEntry", .uid(addDisabledEntry())))
        }
        if config.hideAlarm {
            dataPairs.append(("alarmEntry", .uid(addDisabledEntry())))
        }
        if config.hideRingerSilence {
            dataPairs.append(("ringerSilenceEntry", .uid(addDisabledBoolEntry())))
        }
        if config.hideQuietMode {
            dataPairs.append(("quietModeEntry", .uid(addDisabledQuietModeEntry())))
        }
        if config.hideBluetooth {
            dataPairs.append(("bluetoothEntry", .uid(addDisabledBluetoothEntry())))
        }
        if config.hideMicrophone {
            dataPairs.append(("microphoneEntry", .uid(addDisabledEntry())))
        }
        if config.hideCamera {
            dataPairs.append(("cameraEntry", .uid(addDisabledEntry())))
        }
        if config.hideScreenRecording {
            dataPairs.append(("screenRecordingEntry", .uid(addDisabledEntry())))
        }

        dataPairs.append(("$class", classUID("STStatusBarData", ["STStatusBarData", "NSObject"])))
        objects[dataIndex] = .dict(dataPairs)

        let setClass = classUID("NSSet", ["NSSet", "NSObject"])
        rootPairs.append(("suppressedBackgroundActivityIdentifiers",
                          .uid(add(.dict([
                            ("$class", setClass),
                            ("NS.objects", .array([])),
                          ])))))
        rootPairs.append(("$class", classUID(
            "_SBSystemStatusStatusBarOverridesArchiveRecord",
            ["_SBSystemStatusStatusBarOverridesArchiveRecord", "NSObject"])))
        objects[rootIndex] = .dict(rootPairs)

        let archive = BPValue.dict([
            ("$archiver", .string("NSKeyedArchiver")),
            ("$version", .int(100000)),
            ("$top", .dict([("root", .uid(rootIndex))])),
            ("$objects", .array(objects)),
        ])
        let encoded = BinaryPlist.encode(archive)
        return encoded.isEmpty ? nil : encoded
    }

    /// Convenience builder for carrier-only overrides (used by selftests).
    static func data(primaryCarrier: String?, secondaryCarrier: String?,
                     primaryBars: Int?, secondaryBars: Int?) -> Data? {
        var cfg = SBArchiveConfig()
        if let primaryCarrier, !primaryCarrier.isEmpty {
            cfg.carrierOn = true
            cfg.carrier = primaryCarrier
        }
        if let secondaryCarrier, !secondaryCarrier.isEmpty {
            cfg.secondaryCarrierOn = true
            cfg.secondaryCarrier = secondaryCarrier
        }
        if let primaryBars {
            cfg.gsmOn = true
            cfg.gsmBars = primaryBars
        }
        if let secondaryBars {
            cfg.secondaryGsmOn = true
            cfg.secondaryGsmBars = secondaryBars
        }
        return data(from: cfg)
    }

    /// Resolve binary UIDs through Foundation without loading SpringBoard classes.
    /// A valid non-cellular archive has two nil names. A decoding failure returns nil.
    static func carrierNames(from data: Data) -> (primary: String?, secondary: String?)? {
        guard let bar = decodeBar(from: data) else { return nil }
        return (bar.primary?.name, bar.secondary?.name)
    }

    static func cellularBadges(from data: Data) -> (primary: String?, secondary: String?)? {
        guard let bar = decodeBar(from: data) else { return nil }
        return (bar.primary?.badge, bar.secondary?.badge)
    }

    private static let requiredEntryClasses: [String: String] = [
        "cellularEntry": "STStatusBarDataCellularEntry",
        "secondaryCellularEntry": "STStatusBarDataCellularEntry",
        "timeEntry": "STStatusBarDataStringEntry",
        "shortTimeEntry": "STStatusBarDataStringEntry",
        "mainBatteryEntry": "STStatusBarDataBatteryEntry",
        "wifiEntry": "STStatusBarDataWifiEntry",
        "backNavigationEntry": "STStatusBarDataStringEntry",
        "vpnEntry": "STStatusBarDataEntry",
        "locationEntry": "STStatusBarDataLocationEntry",
        "rotationLockEntry": "STStatusBarDataEntry",
        "alarmEntry": "STStatusBarDataEntry",
        "ringerSilenceEntry": "STStatusBarDataBoolEntry",
        "quietModeEntry": "STStatusBarDataQuietModeEntry",
        "bluetoothEntry": "STStatusBarDataBluetoothEntry",
        "microphoneEntry": "STStatusBarDataEntry",
        "cameraEntry": "STStatusBarDataEntry",
        "screenRecordingEntry": "STStatusBarDataEntry",
    ]

    /// Pre-flight validation executed BEFORE touching SpringBoard's archive file.
    /// Returns nil when valid, or an error reason if malformed / rejected by SystemStatus.
    static func validateForSystem(_ data: Data) -> String? {
        guard data.count >= 64, data.starts(with: Data("bplist00".utf8)) else {
            return "not a binary plist"
        }
        var fmt = PropertyListSerialization.PropertyListFormat.xml
        guard let raw = try? PropertyListSerialization.propertyList(from: data, options: [], format: &fmt),
              fmt == .binary,
              let top = raw as? [String: Any],
              (top["$archiver"] as? String) == "NSKeyedArchiver",
              let objects = top["$objects"] as? [Any], !objects.isEmpty else {
            return "binary plist round-trip failed"
        }
        // Reject any STStatusBarData dict containing unknown entry keys.
        let dicts = objects.compactMap { $0 as? [String: Any] }
        let statusDataClassIndices = Set(objects.enumerated().compactMap { idx, obj -> Int? in
            guard let d = obj as? [String: Any],
                  (d["$classname"] as? String) == "STStatusBarData" else { return nil }
            return idx
        })
        guard !statusDataClassIndices.isEmpty else {
            return "missing STStatusBarData class descriptor"
        }
        for d in dicts where d.keys.contains(where: { requiredEntryClasses[$0] != nil }) {
            for k in d.keys where k != "$class" && requiredEntryClasses[k] == nil {
                return "unexpected STStatusBarData key: \(k)"
            }
        }
        // Strict exact-subclass unarchive check (blocks v0.1.4 wrong-subclass crashes on all platforms).
        if let subclassErr = validateExactSubclasses(data) {
            return subclassErr
        }
        guard decodeBar(from: data) != nil else {
            return "projection unarchive check failed"
        }
        #if os(iOS)
        _ = dlopen("/System/Library/PrivateFrameworks/SystemStatus.framework/SystemStatus", RTLD_LAZY)
        if let stDataClass = NSClassFromString("STStatusBarData") {
            guard let decoder = try? NSKeyedUnarchiver(forReadingFrom: data) else {
                return "NSKeyedUnarchiver init failed"
            }
            decoder.requiresSecureCoding = true
            decoder.decodingFailurePolicy = .setErrorAndReturn
            LiveSystemStatusRecord.statusBarDataClass = stDataClass
            decoder.setClass(LiveSystemStatusRecord.self, forClassName: "_SBSystemStatusStatusBarOverridesArchiveRecord")
            let rec = decoder.decodeObject(of: LiveSystemStatusRecord.self, forKey: NSKeyedArchiveRootObjectKey)
            decoder.finishDecoding()
            if let err = decoder.error {
                return "SystemStatus rejected archive: \(err.localizedDescription)"
            }
            guard let stObj = rec?.statusBarData as? NSObject else {
                return "SystemStatus decoded nil STStatusBarData"
            }
            for (key, expectedClass) in requiredEntryClasses {
                if stObj.responds(to: NSSelectorFromString(key)),
                   let entry = stObj.value(forKey: key) as? NSObject {
                    let actualClass = NSStringFromClass(type(of: entry))
                    if actualClass != expectedClass {
                        return "SystemStatus subclass mismatch for \(key): expected \(expectedClass), got \(actualClass)"
                    }
                }
            }
        }
        #endif
        return nil
    }

    private static func validateExactSubclasses(_ data: Data) -> String? {
        guard let decoder = try? NSKeyedUnarchiver(forReadingFrom: data) else {
            return "strict NSKeyedUnarchiver init failed"
        }
        decoder.requiresSecureCoding = true
        decoder.decodingFailurePolicy = .setErrorAndReturn
        decoder.setClass(StrictRecord.self, forClassName: "_SBSystemStatusStatusBarOverridesArchiveRecord")
        decoder.setClass(StrictBarData.self, forClassName: "STStatusBarData")
        decoder.setClass(StrictCellularEntry.self, forClassName: "STStatusBarDataCellularEntry")
        decoder.setClass(StrictStringEntry.self, forClassName: "STStatusBarDataStringEntry")
        decoder.setClass(StrictBatteryEntry.self, forClassName: "STStatusBarDataBatteryEntry")
        decoder.setClass(StrictWifiEntry.self, forClassName: "STStatusBarDataWifiEntry")
        decoder.setClass(StrictBaseEntry.self, forClassName: "STStatusBarDataEntry")
        decoder.setClass(StrictLocationEntry.self, forClassName: "STStatusBarDataLocationEntry")
        decoder.setClass(StrictBoolEntry.self, forClassName: "STStatusBarDataBoolEntry")
        decoder.setClass(StrictQuietModeEntry.self, forClassName: "STStatusBarDataQuietModeEntry")
        decoder.setClass(StrictBluetoothEntry.self, forClassName: "STStatusBarDataBluetoothEntry")
        let rec = decoder.decodeObject(of: StrictRecord.self, forKey: NSKeyedArchiveRootObjectKey)
        decoder.finishDecoding()
        if let err = decoder.error {
            return "strict subclass check failed: \(err.localizedDescription)"
        }
        guard rec?.bar != nil else {
            return "strict subclass check decoded nil statusBarData"
        }
        return nil
    }

    // Disjoint proxy classes (none inherits from StrictBaseEntry) so encoding a base
    // STStatusBarDataEntry for locationEntry / quietModeEntry / ringerSilenceEntry /
    // bluetoothEntry fails NSKeyedUnarchiver's class check immediately.
    @objc(FacetStrictRecord)
    private final class StrictRecord: NSObject, NSSecureCoding {
        static var supportsSecureCoding: Bool { true }
        let bar: StrictBarData?
        required init?(coder: NSCoder) {
            bar = coder.decodeObject(of: StrictBarData.self, forKey: "statusBarData")
            _ = coder.decodeObject(of: [NSSet.self, NSString.self],
                                   forKey: "suppressedBackgroundActivityIdentifiers")
        }
        func encode(with coder: NSCoder) { coder.failWithError(CocoaError(.featureUnsupported)) }
    }

    @objc(FacetStrictBarData)
    private final class StrictBarData: NSObject, NSSecureCoding {
        static var supportsSecureCoding: Bool { true }
        required init?(coder: NSCoder) {
            _ = coder.decodeObject(of: StrictCellularEntry.self, forKey: "cellularEntry")
            _ = coder.decodeObject(of: StrictCellularEntry.self, forKey: "secondaryCellularEntry")
            _ = coder.decodeObject(of: StrictStringEntry.self, forKey: "timeEntry")
            _ = coder.decodeObject(of: StrictStringEntry.self, forKey: "shortTimeEntry")
            _ = coder.decodeObject(of: StrictBatteryEntry.self, forKey: "mainBatteryEntry")
            _ = coder.decodeObject(of: StrictWifiEntry.self, forKey: "wifiEntry")
            _ = coder.decodeObject(of: StrictStringEntry.self, forKey: "backNavigationEntry")
            _ = coder.decodeObject(of: StrictBaseEntry.self, forKey: "vpnEntry")
            _ = coder.decodeObject(of: StrictLocationEntry.self, forKey: "locationEntry")
            _ = coder.decodeObject(of: StrictBaseEntry.self, forKey: "rotationLockEntry")
            _ = coder.decodeObject(of: StrictBaseEntry.self, forKey: "alarmEntry")
            _ = coder.decodeObject(of: StrictBoolEntry.self, forKey: "ringerSilenceEntry")
            _ = coder.decodeObject(of: StrictQuietModeEntry.self, forKey: "quietModeEntry")
            _ = coder.decodeObject(of: StrictBluetoothEntry.self, forKey: "bluetoothEntry")
            _ = coder.decodeObject(of: StrictBaseEntry.self, forKey: "microphoneEntry")
            _ = coder.decodeObject(of: StrictBaseEntry.self, forKey: "cameraEntry")
            _ = coder.decodeObject(of: StrictBaseEntry.self, forKey: "screenRecordingEntry")
        }
        func encode(with coder: NSCoder) { coder.failWithError(CocoaError(.featureUnsupported)) }
    }

    @objc(FacetStrictCellularEntry)
    private final class StrictCellularEntry: NSObject, NSSecureCoding {
        static var supportsSecureCoding: Bool { true }
        required init?(coder: NSCoder) {
            _ = coder.decodeObject(of: NSString.self, forKey: "string")
            _ = coder.decodeObject(of: NSString.self, forKey: "crossfadeString")
            _ = coder.decodeObject(of: NSString.self, forKey: "badgeString")
            _ = coder.decodeObject(of: NSString.self, forKey: "suffixString")
        }
        func encode(with coder: NSCoder) { coder.failWithError(CocoaError(.featureUnsupported)) }
    }

    @objc(FacetStrictStringEntry)
    private final class StrictStringEntry: NSObject, NSSecureCoding {
        static var supportsSecureCoding: Bool { true }
        required init?(coder: NSCoder) {
            _ = coder.decodeObject(of: NSString.self, forKey: "stringValue")
        }
        func encode(with coder: NSCoder) { coder.failWithError(CocoaError(.featureUnsupported)) }
    }

    @objc(FacetStrictBatteryEntry)
    private final class StrictBatteryEntry: NSObject, NSSecureCoding {
        static var supportsSecureCoding: Bool { true }
        required init?(coder: NSCoder) {
            _ = coder.decodeObject(of: NSString.self, forKey: "detailString")
        }
        func encode(with coder: NSCoder) { coder.failWithError(CocoaError(.featureUnsupported)) }
    }

    @objc(FacetStrictWifiEntry)
    private final class StrictWifiEntry: NSObject, NSSecureCoding {
        static var supportsSecureCoding: Bool { true }
        required init?(coder: NSCoder) {
            _ = coder.decodeObject(of: NSString.self, forKey: "string")
        }
        func encode(with coder: NSCoder) { coder.failWithError(CocoaError(.featureUnsupported)) }
    }

    @objc(FacetStrictBaseEntry)
    private final class StrictBaseEntry: NSObject, NSSecureCoding {
        static var supportsSecureCoding: Bool { true }
        required init?(coder: NSCoder) {}
        func encode(with coder: NSCoder) { coder.failWithError(CocoaError(.featureUnsupported)) }
    }

    @objc(FacetStrictLocationEntry)
    private final class StrictLocationEntry: NSObject, NSSecureCoding {
        static var supportsSecureCoding: Bool { true }
        required init?(coder: NSCoder) {}
        func encode(with coder: NSCoder) { coder.failWithError(CocoaError(.featureUnsupported)) }
    }

    @objc(FacetStrictBoolEntry)
    private final class StrictBoolEntry: NSObject, NSSecureCoding {
        static var supportsSecureCoding: Bool { true }
        required init?(coder: NSCoder) {}
        func encode(with coder: NSCoder) { coder.failWithError(CocoaError(.featureUnsupported)) }
    }

    @objc(FacetStrictQuietModeEntry)
    private final class StrictQuietModeEntry: NSObject, NSSecureCoding {
        static var supportsSecureCoding: Bool { true }
        required init?(coder: NSCoder) {
            _ = coder.decodeObject(of: NSString.self, forKey: "focusName")
            _ = coder.decodeObject(of: NSString.self, forKey: "imageName")
        }
        func encode(with coder: NSCoder) { coder.failWithError(CocoaError(.featureUnsupported)) }
    }

    @objc(FacetStrictBluetoothEntry)
    private final class StrictBluetoothEntry: NSObject, NSSecureCoding {
        static var supportsSecureCoding: Bool { true }
        required init?(coder: NSCoder) {
            _ = coder.decodeObject(of: StrictBatteryEntry.self, forKey: "batteryEntry")
        }
        func encode(with coder: NSCoder) { coder.failWithError(CocoaError(.featureUnsupported)) }
    }

    #if os(iOS)
    @objc(FacetLiveSystemStatusRecord)
    private final class LiveSystemStatusRecord: NSObject, NSSecureCoding {
        static var supportsSecureCoding: Bool { true }
        static var statusBarDataClass: AnyClass?

        let statusBarData: AnyObject?
        let suppressed: NSSet?

        required init?(coder: NSCoder) {
            if let cls = Self.statusBarDataClass {
                statusBarData = coder.decodeObject(of: [cls], forKey: "statusBarData") as AnyObject?
            } else {
                statusBarData = nil
            }
            suppressed = coder.decodeObject(of: [NSSet.self, NSString.self],
                                            forKey: "suppressedBackgroundActivityIdentifiers") as? NSSet
        }

        func encode(with coder: NSCoder) {
            coder.failWithError(CocoaError(.featureUnsupported))
        }
    }
    #endif

    private static func decodeBar(from data: Data) -> BarData? {
        guard let decoder = try? NSKeyedUnarchiver(forReadingFrom: data) else {
            return nil
        }
        decoder.requiresSecureCoding = true
        decoder.decodingFailurePolicy = .setErrorAndReturn
        decoder.setClass(Record.self, forClassName: "_SBSystemStatusStatusBarOverridesArchiveRecord")
        decoder.setClass(BarData.self, forClassName: "STStatusBarData")
        decoder.setClass(Cellular.self, forClassName: "STStatusBarDataCellularEntry")
        let record = decoder.decodeObject(of: Record.self, forKey: NSKeyedArchiveRootObjectKey)
        decoder.finishDecoding()
        guard decoder.error == nil, let bar = record?.bar else {
            return nil
        }
        return bar
    }

    /// Read-only projections keep unrelated entries out of carrier diagnostics.
    @objc(FacetStatusBarRecord)
    private final class Record: NSObject, NSSecureCoding {
        static var supportsSecureCoding: Bool { true }

        let bar: BarData?

        required init?(coder: NSCoder) {
            bar = coder.decodeObject(of: BarData.self, forKey: "statusBarData")
        }

        func encode(with coder: NSCoder) {
            coder.failWithError(CocoaError(.featureUnsupported))
        }
    }

    @objc(FacetStatusBarData)
    private final class BarData: NSObject, NSSecureCoding {
        static var supportsSecureCoding: Bool { true }

        let primary: Cellular?
        let secondary: Cellular?

        required init?(coder: NSCoder) {
            primary = coder.decodeObject(of: Cellular.self, forKey: "cellularEntry")
            secondary = coder.decodeObject(of: Cellular.self, forKey: "secondaryCellularEntry")
        }

        func encode(with coder: NSCoder) {
            coder.failWithError(CocoaError(.featureUnsupported))
        }
    }

    @objc(FacetStatusBarCellular)
    private final class Cellular: NSObject, NSSecureCoding {
        static var supportsSecureCoding: Bool { true }

        let name: String?
        let badge: String?

        required init?(coder: NSCoder) {
            name = coder.decodeObject(of: NSString.self, forKey: "string") as String?
            badge = coder.decodeObject(of: NSString.self, forKey: "badgeString") as String?
        }

        func encode(with coder: NSCoder) {
            coder.failWithError(CocoaError(.featureUnsupported))
        }
    }
}

// MARK: - archive 読回パーサ（2.2.2）
//
// 2.2.1 実機ログで「archive は存在し $objects 19 件あるのに
// STStatusBarData が見つかりません」となった原因は読回側のバグ:
// PropertyListSerialization で binary plist を読むと UID 参照は
// ["CF$UID": n] 辞書にはならず（それは XML 形式での表現）、
// CFKeyedArchiverUID オブジェクトとして返るため、辞書前提の
// resolve() が全参照で失敗していた。生成側 archive 自体は
// Facet 準拠で、VPN 非表示が実機で効いたこととも整合する。
// ここでは Foundation の表現に依存しない自前 bplist パーサで
// $objects グラフを直接読む。XML 形式の archive（他ツール製）も
// フォールバックで読めるようにする。
extension StatusBarArchive {
    enum ArchiveNode {
        case dict([(String, ArchiveNode)])
        case array([ArchiveNode])
        case string(String)
        case int(Int64)
        case bool(Bool)
        case uid(Int)
        case null
        case other(String)

        var pairs: [(String, ArchiveNode)]? {
            if case .dict(let p) = self { return p }
            return nil
        }
        func value(forKey key: String) -> ArchiveNode? {
            pairs?.first { $0.0 == key }?.1
        }
        var stringValue: String? {
            if case .string(let s) = self { return s }
            return nil
        }
        var intValue: Int64? {
            switch self {
            case .int(let v): return v
            case .bool(let b): return b ? 1 : 0
            default: return nil
            }
        }
        var boolValue: Bool? {
            switch self {
            case .bool(let b): return b
            case .int(let v): return v != 0
            default: return nil
            }
        }
    }

    struct ArchiveGraph {
        /// $objects の中身（UID の参照先）。
        let objects: [ArchiveNode]
        /// $top の中身。
        let top: [(String, ArchiveNode)]

        func resolve(_ node: ArchiveNode?) -> ArchiveNode? {
            guard let node else { return nil }
            if case .uid(let idx) = node, objects.indices.contains(idx) {
                return objects[idx]
            }
            return node
        }

        func className(of node: ArchiveNode?) -> String? {
            guard let dict = resolve(node),
                  let classDict = resolve(dict.value(forKey: "$class")) else { return nil }
            return classDict.value(forKey: "$classname")?.stringValue
        }

        /// $objects 内の全 $classname（クラス定義オブジェクト）を
        /// インデックス付きで列挙する。診断用。
        var classDefinitions: [(Int, String)] {
            objects.enumerated().compactMap { idx, obj in
                guard let name = obj.value(forKey: "$classname")?.stringValue else { return nil }
                return (idx, name)
            }
        }

        /// $top.root を解決した root オブジェクト。
        var root: ArchiveNode? {
            resolve(top.first { $0.0 == "root" }?.1)
        }

        /// STStatusBarData を root.statusBarData 経由で辿り、
        /// 無ければ $objects 全走査でクラス名一致を探す。
        var statusBarData: ArchiveNode? {
            if let viaRoot = resolve(root?.value(forKey: "statusBarData")),
               viaRoot.pairs != nil {
                return viaRoot
            }
            return objects.first { className(of: $0) == "STStatusBarData" }
        }
    }

    /// archive データを $objects グラフとして読む。読めなければ nil。
    static func parseGraph(_ data: Data) -> ArchiveGraph? {
        if data.starts(with: Data("bplist00".utf8)) {
            return parseBinaryGraph(data)
        }
        return parseXMLGraph(data)
    }

    private static func graph(fromTopNode topNode: ArchiveNode) -> ArchiveGraph? {
        guard let objectsNode = topNode.value(forKey: "$objects"),
              case .array(let objects) = objectsNode else { return nil }
        let top = topNode.value(forKey: "$top")?.pairs ?? []
        return ArchiveGraph(objects: objects, top: top)
    }

    // MARK: binary plist 自前パーサ

    private static func parseBinaryGraph(_ data: Data) -> ArchiveGraph? {
        let bytes = [UInt8](data)
        guard bytes.count >= 8 + 32 else { return nil }
        let trailer = bytes.count - 32
        let offsetSize = Int(bytes[trailer + 6])
        let refSize = Int(bytes[trailer + 7])
        func beInt(_ start: Int, _ count: Int) -> Int64 {
            var v: Int64 = 0
            for i in 0..<count { v = (v << 8) | Int64(bytes[start + i]) }
            return v
        }
        let objectCount = Int(beInt(trailer + 8, 8))
        let topIndex = Int(beInt(trailer + 16, 8))
        let offsetTable = Int(beInt(trailer + 24, 8))
        guard offsetSize > 0, offsetSize <= 8, refSize > 0, refSize <= 8,
              objectCount > 0, objectCount < 1_000_000,
              topIndex >= 0, topIndex < objectCount,
              offsetTable >= 8, offsetTable + objectCount * offsetSize <= trailer else { return nil }
        var offsets: [Int] = []
        for i in 0..<objectCount {
            offsets.append(Int(beInt(offsetTable + i * offsetSize, offsetSize)))
        }

        func parseObject(_ index: Int, depth: Int) -> ArchiveNode? {
            guard depth < 64, offsets.indices.contains(index) else { return nil }
            var pos = offsets[index]
            guard pos >= 8, pos < offsetTable else { return nil }
            let marker = bytes[pos]; pos += 1
            let type = marker & 0xF0
            var info = Int(marker & 0x0F)
            // 拡張カウント（info == 0xF のとき直後に int オブジェクト）
            func readCount() -> Int? {
                if info != 0x0F { return info }
                guard pos < offsetTable else { return nil }
                let intMarker = bytes[pos]; pos += 1
                guard intMarker & 0xF0 == 0x10 else { return nil }
                let n = 1 << Int(intMarker & 0x0F)
                guard n <= 8, pos + n <= offsetTable else { return nil }
                let v = beInt(pos, n); pos += n
                guard v >= 0, v < 1_000_000 else { return nil }
                return Int(v)
            }
            func readRef() -> Int? {
                guard pos + refSize <= offsetTable else { return nil }
                let v = Int(beInt(pos, refSize)); pos += refSize
                return v
            }
            switch type {
            case 0x00:
                switch info {
                case 0x0: return .null
                case 0x8: return .bool(false)
                case 0x9: return .bool(true)
                default: return .other("simple(\(info))")
                }
            case 0x10:
                let n = 1 << info
                guard n <= 8, pos + n <= offsetTable else { return nil }
                var v = beInt(pos, n)
                // 符号拡張（最上位ビットが立っていれば負数）
                if n < 8, bytes[pos] & 0x80 != 0 { v -= Int64(1) << Int64(n * 8) }
                return .int(v)
            case 0x20:
                return .other("real")
            case 0x30:
                return .other("date")
            case 0x40:
                guard let count = readCount() else { return nil }
                return .other("data(\(count)バイト)")
            case 0x50:
                guard let count = readCount(), pos + count <= offsetTable else { return nil }
                return .string(String(decoding: bytes[pos..<(pos + count)], as: UTF8.self))
            case 0x60:
                guard let count = readCount(), pos + count * 2 <= offsetTable else { return nil }
                var units: [UInt16] = []
                for i in 0..<count {
                    units.append(UInt16(bytes[pos + i * 2]) << 8 | UInt16(bytes[pos + i * 2 + 1]))
                }
                return .string(String(decoding: units, as: UTF16.self))
            case 0x80:
                let n = info + 1
                guard n <= 8, pos + n <= offsetTable else { return nil }
                return .uid(Int(beInt(pos, n)))
            case 0xA0, 0xC0:
                guard let count = readCount() else { return nil }
                var items: [ArchiveNode] = []
                for _ in 0..<count {
                    guard let ref = readRef(), let item = parseObject(ref, depth: depth + 1) else { return nil }
                    items.append(item)
                }
                return .array(items)
            case 0xD0:
                guard let count = readCount() else { return nil }
                var keyRefs: [Int] = []
                for _ in 0..<count {
                    guard let ref = readRef() else { return nil }
                    keyRefs.append(ref)
                }
                var pairs: [(String, ArchiveNode)] = []
                for keyRef in keyRefs {
                    guard let valueRef = readRef(),
                          let keyNode = parseObject(keyRef, depth: depth + 1),
                          let key = keyNode.stringValue,
                          let value = parseObject(valueRef, depth: depth + 1) else { return nil }
                    pairs.append((key, value))
                }
                return .dict(pairs)
            default:
                return .other("型0x\(String(type, radix: 16))")
            }
        }

        guard let topNode = parseObject(topIndex, depth: 0) else { return nil }
        return graph(fromTopNode: topNode)
    }

    // MARK: XML plist フォールバック（他ツール製 archive 用）

    private static func parseXMLGraph(_ data: Data) -> ArchiveGraph? {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) else {
            return nil
        }
        func convert(_ value: Any) -> ArchiveNode {
            if let dict = value as? [String: Any] {
                if dict.count == 1, let uid = dict["CF$UID"] as? NSNumber {
                    return .uid(uid.intValue)
                }
                return .dict(dict.map { ($0.key, convert($0.value)) })
            }
            if let array = value as? [Any] { return .array(array.map(convert)) }
            if let string = value as? String { return .string(string) }
            if let number = value as? NSNumber {
                if CFGetTypeID(number as CFTypeRef) == CFBooleanGetTypeID() {
                    return .bool(number.boolValue)
                }
                return .int(number.int64Value)
            }
            return .other(String(describing: type(of: value)))
        }
        return graph(fromTopNode: convert(plist))
    }
}
