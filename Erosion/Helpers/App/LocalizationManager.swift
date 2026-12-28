//
//  LocalizationManager.swift
//  Erosion
//

import Foundation
import Combine
import SwiftUI

public enum AppLanguageMode: String, CaseIterable, Identifiable, Sendable {
    case system = "system"
    case ja = "ja"
    case zhHans = "zh-Hans"
    case en = "en"

    nonisolated public var id: String { rawValue }
}

private final class LocalizationBundleState: @unchecked Sendable {
    nonisolated static let shared = LocalizationBundleState()
    private let lock = NSLock()
    private var cachedCode: String = "ja"
    private var cachedBundle: Bundle = .main

    nonisolated init() {
        reloadFromDefaults()
    }

    nonisolated static func detectSystemLanguageCode() -> String {
        let globalLangs = UserDefaults.standard.volatileDomain(forName: UserDefaults.globalDomain)["AppleLanguages"] as? [String]
        let candidates = (globalLangs?.isEmpty == false) ? globalLangs! : Locale.preferredLanguages
        if let first = candidates.first?.lowercased() {
            if first.hasPrefix("ja") {
                return "ja"
            }
            if first.hasPrefix("zh") {
                return "zh-Hans"
            }
            return "en"
        }
        return "ja"
    }

    nonisolated func reloadFromDefaults() {
        let raw = UserDefaults.standard.string(forKey: "appLanguageMode") ?? "ja"
        let resolved: String
        switch raw {
        case "en":
            resolved = "en"
        case "ja":
            resolved = "ja"
        case "zh-Hans":
            resolved = "zh-Hans"
        default:
            resolved = Self.detectSystemLanguageCode()
        }
        let bundle: Bundle
        if let path = Bundle.main.path(forResource: resolved, ofType: "lproj"),
           let sub = Bundle(path: path) {
            bundle = sub
        } else {
            bundle = .main
        }
        lock.lock()
        cachedCode = resolved
        cachedBundle = bundle
        lock.unlock()
    }

    nonisolated var snapshot: (code: String, bundle: Bundle) {
        lock.lock()
        defer { lock.unlock() }
        return (cachedCode, cachedBundle)
    }
}

public final class LocalizationManager: ObservableObject {
    public static let shared = LocalizationManager()
    nonisolated public static let defaultsKey = "appLanguageMode"

    @Published public var languageModeRaw: String {
        didSet {
            guard oldValue != languageModeRaw else { return }
            UserDefaults.standard.set(languageModeRaw, forKey: Self.defaultsKey)
            switch languageModeRaw {
            case "en":
                UserDefaults.standard.set(["en"], forKey: "AppleLanguages")
            case "ja":
                UserDefaults.standard.set(["ja"], forKey: "AppleLanguages")
            case "zh-Hans":
                UserDefaults.standard.set(["zh-Hans"], forKey: "AppleLanguages")
            default:
                UserDefaults.standard.removeObject(forKey: "AppleLanguages")
            }
            LocalizationBundleState.shared.reloadFromDefaults()
            refreshID = UUID()
        }
    }

    @Published public private(set) var refreshID = UUID()

    private init() {
        self.languageModeRaw = UserDefaults.standard.string(forKey: Self.defaultsKey) ?? "ja"
        LocalizationBundleState.shared.reloadFromDefaults()
    }

    nonisolated public static var effectiveLanguageCode: String {
        LocalizationBundleState.shared.snapshot.code
    }

    nonisolated public static var isEnglish: Bool {
        effectiveLanguageCode == "en"
    }

    nonisolated public static var isJapanese: Bool {
        effectiveLanguageCode == "ja"
    }

    nonisolated public static var effectiveLocale: Locale {
        Locale(identifier: effectiveLanguageCode)
    }

    nonisolated public static var activeBundle: Bundle {
        LocalizationBundleState.shared.snapshot.bundle
    }

    public var effectiveLocale: Locale {
        Self.effectiveLocale
    }

    public var isEnglish: Bool {
        Self.isEnglish
    }

    public var isJapanese: Bool {
        Self.isJapanese
    }

    nonisolated public static func localizedKey(_ key: String) -> String {
        guard !key.isEmpty else { return key }
        let snap = LocalizationBundleState.shared.snapshot
        guard snap.code != "zh-Hans" else { return key }
        let resolved = snap.bundle.localizedString(forKey: key, value: key, table: nil)
        if resolved != key {
            return resolved
        }
        if snap.code == "ja", let ja = JaStrings.dict[key] {
            return ja
        }
        return resolved
    }
}

@inline(__always)
nonisolated public func L(_ value: String.LocalizationValue) -> String {
    let snap = LocalizationBundleState.shared.snapshot
    return String(
        localized: value,
        bundle: snap.bundle,
        locale: Locale(identifier: snap.code)
    )
}

@inline(__always)
nonisolated public func Bi(_ zh: String, _ en: String) -> String {
    if LocalizationManager.isJapanese {
        return JaStrings.dict[zh] ?? JaStrings.dict[en] ?? en
    }
    return LocalizationManager.isEnglish ? en : zh
}

@inline(__always)
nonisolated public func Bi(_ zh: String, _ en: String, _ ja: String) -> String {
    if LocalizationManager.isJapanese {
        return ja
    }
    return LocalizationManager.isEnglish ? en : zh
}

public extension String {
    nonisolated var loc: String {
        LocalizationManager.localizedKey(self)
    }
}
