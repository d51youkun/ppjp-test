// JaStrings.swift — Japanese translations for Bi()/localizedKey dictionary lookup.
// Data lives in JaStrings.json (keys are zh-Hans and en source strings).
import Foundation

nonisolated enum JaStrings {
    static let dict: [String: String] = {
        guard let url = Bundle.main.url(forResource: "JaStrings", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: String].self, from: data) else {
            return [:]
        }
        return decoded
    }()
}
