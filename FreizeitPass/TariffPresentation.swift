import Foundation

/// Presentation/identity helpers shared by the tariff list, picker and remote comparison.
/// Only explicit audience suffixes are removed; season and other qualifiers stay intact.
enum TariffPresentation {
    static func groupName(_ name: String, audience: String) -> String {
        let labels: [String: String] = [
            "adult": "Erwachsene(?:r|n)?|Adults?",
            "child": "Kinder?|Child(?:ren)?|Kids?",
            "youth": "Jugendliche(?:r|n)?|Jugend|Youths?|Teen(?:ager)?s?",
            "senior": "Senior(?:en|in|innen)?|Seniors?"
        ]
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let label = labels[audience] else { return trimmed }
        // E.g. 2 Stunden – Kinder (Winter 2026/27) -> 2 Stunden (Winter 2026/27).
        let pattern = #"\s+[-–—]\s+(?:"# + label + #")(?=\s*(?:\([^()]*\)\s*)?$)"#
        let result = trimmed.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? trimmed : result
    }

    static func audienceRank(_ audience: String) -> Int {
        switch audience {
        case "adult": return 0
        case "child": return 1
        case "youth": return 2
        case "senior": return 3
        default: return 4
        }
    }

    static func preferenceRank(_ audience: String, for profile: String) -> Int {
        if audience == profile { return 0 }
        if audience == "general" { return 1 }
        return 2
    }

    static func preferredTariff<T>(in tariffs: [T], for profile: String,
                                   audience: (T) -> String) -> T? {
        tariffs.first { audience($0) == profile }
            ?? tariffs.first { audience($0) == "general" }
    }

    static func tariff<T, ID: Equatable>(with id: ID, in tariffs: [T],
                                         identifier: (T) -> ID) -> T? {
        tariffs.first { identifier($0) == id }
    }

    static func validProfileAmount(_ text: String) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && BonusAmounts.parse(text) != nil
    }

    static func priceText(_ price: Double, locale: Locale) -> String {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .currency
        formatter.currencyCode = "EUR"
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: price)) ?? String(format: "%.2f EUR", price)
    }

    struct Signature: Hashable {
        let name: String
        let price: Double
        let audience: String
    }

    /// Compare a multiset: audience changes and duplicate counts must not be lost.
    static func signatures(_ values: [Signature]) -> [Signature: Int] {
        values.reduce(into: [:]) { $0[$1, default: 0] += 1 }
    }
}
