// Seasonal eligibility for recommendations. This is not a live opening-status service.
import Foundation

extension Facility {
    func isSuitableForSuggestion(on date: Date = Date(), maxTemperature: Double? = nil) -> Bool {
        let cal = SeasonManager.calendar
        let month = cal.component(.month, from: date)
        let hours = openingHours.lowercased()
        let identity = (name + " " + facilityDescription).lowercased()
        let hasIndoorPool = ["hallenbad", "therme", "indoor"].contains { identity.contains($0) }
        let outdoorPool = category == .schwimmbad && !hasIndoorPool
            && (season == .summer || kind == .outdoor)

        // A dated summer closure is a closure, not an opening period.
        if SuggestionAvailability.isClosed(hours: hours, on: date) { return false }

        if outdoorPool {
            let allowedMonths = SuggestionAvailability.monthRange(in: hours) ?? (5, 9)
            guard SuggestionAvailability.contains(month: month, range: allowedMonths) else { return false }
            if let maxTemperature, maxTemperature < 20 { return false }
        } else if season == .summer && !hasIndoorPool {
            let range = SuggestionAvailability.monthRange(in: hours) ?? (5, 10)
            guard SuggestionAvailability.contains(month: month, range: range) else { return false }
        } else if season == .winter {
            let range = SuggestionAvailability.monthRange(in: hours) ?? (11, 3)
            guard SuggestionAvailability.contains(month: month, range: range) else { return false }
        }

        // A visit earlier today must not consume another suggestion for a one-entry-per-day facility.
        if oneEntryPerDay && visitsArray.contains(where: { cal.isDate($0.date, inSameDayAs: date) }) {
            return false
        }
        return true
    }
}

/// Pure date/text helpers, kept independent of SwiftUI and persistence.
enum SuggestionAvailability {
    static func contains(month: Int, range: (Int, Int)) -> Bool {
        range.0 <= range.1 ? (range.0...range.1).contains(month)
                          : month >= range.0 || month <= range.1
    }

    static func monthRange(in text: String) -> (Int, Int)? {
        let months = ["jan": 1, "feb": 2, "mar": 3, "mär": 3, "mae": 3,
                      "apr": 4, "mai": 5, "may": 5, "jun": 6, "jul": 7,
                      "aug": 8, "sep": 9, "okt": 10, "oct": 10, "nov": 11, "dez": 12, "dec": 12]
        let names = "januar|january|jan|februar|february|feb|märz|maerz|march|mar|april|apr|mai|may|juni|june|jun|juli|july|jul|august|aug|september|sept|sep|oktober|october|okt|oct|november|nov|dezember|december|dez|dec"
        let pattern = "\\b(" + names + ")\\.?\\s*(?:–|—|-|bis|to)\\s*(" + names + ")\\b"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let a = Range(match.range(at: 1), in: text), let b = Range(match.range(at: 2), in: text),
              let first = months[String(text[a].lowercased().prefix(3))],
              let last = months[String(text[b].lowercased().prefix(3))] else { return nil }
        return (first, last)
    }

    static func isClosed(hours: String, on date: Date) -> Bool {
        let text = hours.lowercased()
        let closureWords = ["sperre", "geschlossen", "revision", "closed"]
        guard closureWords.contains(where: { text.contains($0) }) else { return false }
        let cal = SeasonManager.calendar
        let year = cal.component(.year, from: date)
        // e.g. "Sommersperre von 4.7. bis 6.9.2026". Explicit years expire.
        let pattern = #"(\d{1,2})\.(\d{1,2})\.(\d{4})?\s*(?:bis|–|—|-)\s*(\d{1,2})\.(\d{1,2})\.(\d{4})?"#
        if let regex = try? NSRegularExpression(pattern: pattern) {
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                // Only date ranges near a closure marker; weekday restrictions elsewhere stay untouched.
                let before = (text as NSString).substring(to: match.range.location)
                let prefix = String(before.suffix(60))
                guard closureWords.contains(where: { prefix.contains($0) }) else { continue }
                func number(_ i: Int) -> Int? {
                    guard let r = Range(match.range(at: i), in: text) else { return nil }
                    return Int(text[r])
                }
                guard let d1 = number(1), let m1 = number(2), let d2 = number(4), let m2 = number(5),
                      (1...12).contains(m1), (1...12).contains(m2),
                      (1...31).contains(d1), (1...31).contains(d2) else { continue }
                let crossesYear = (m1 * 100 + d1) > (m2 * 100 + d2)
                let explicitStart = number(3), explicitEnd = number(6)
                let y1: Int
                let y2: Int
                if let explicitStart {
                    y1 = explicitStart; y2 = explicitEnd ?? (y1 + (crossesYear ? 1 : 0))
                } else if let explicitEnd {
                    y2 = explicitEnd; y1 = y2 - (crossesYear ? 1 : 0)
                } else {
                    let currentDay = cal.component(.month, from: date) * 100 + cal.component(.day, from: date)
                    y1 = crossesYear && currentDay <= m2 * 100 + d2 ? year - 1 : year
                    y2 = y1 + (crossesYear ? 1 : 0)
                }
                guard let start = cal.date(from: DateComponents(year: y1, month: m1, day: d1)),
                      let lastDay = cal.date(from: DateComponents(year: y2, month: m2, day: d2)),
                      let end = cal.date(byAdding: .day, value: 1, to: lastDay) else { continue }
                if date >= start && date < end { return true }
            }
        }
        // Long construction closure, e.g. "umbaubedingt bis 2028 geschlossen".
        if let regex = try? NSRegularExpression(pattern: #"bis\s+(\d{4})\s+geschlossen"#),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let r = Range(match.range(at: 1), in: text), let endYear = Int(text[r]) {
            return year <= endYear
        }
        return false
    }
}
