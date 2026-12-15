import Foundation
// Lightweight fixtures; the production season / recommendation source follows verbatim.
final class AppSettings { var seasonStartTimestamp: Double = 0; var ticketPrice: Double = 0 }
enum Category { case schwimmbad, sonstiges }
enum FacilitySeason { case summer, winter, yearRound }
enum FacilityKind { case indoor, outdoor, mixed }
final class Visit { var date: Date; var savedAmount: Double
    init(_ date: Date, _ saved: Double = 0) { self.date = date; self.savedAmount = saved }
}
final class Facility {
    var name = ""; var facilityDescription = ""; var openingHours = ""
    var category: Category = .schwimmbad; var season: FacilitySeason = .summer
    var kind: FacilityKind = .outdoor; var oneEntryPerDay = false
    var visitsArray: [Visit] = []
}

//
//  Seasons.swift
//  FreizeitPass
//
//  Verwaltung der Ticket-Saisonen.
//
//  Eine Saison läuft vom 1. Oktober bis 30. September des Folgejahres.
//  Besuche werden über ihr Datum einer Saison zugeordnet – dadurch braucht es
//  KEIN neues Feld im Datenmodell (und damit kein Löschen der App).
//
//  Beim Archivieren wird der Stand der alten Saison als Momentaufnahme
//  gespeichert; die Besuche selbst bleiben unangetastet.
//

import Foundation

// MARK: - Eine abgeschlossene Saison

struct ArchivedSeason: Codable, Identifiable, Equatable {
    var id: String { label }
    let label: String          // z. B. "2025/26"
    let ticketPrice: Double
    let start: Date
    let end: Date
    let savedTotal: Double     // Momentaufnahme beim Archivieren
    let visitCount: Int
    let archivedAt: Date

    var isPaidOff: Bool { ticketPrice > 0 && savedTotal >= ticketPrice }
    var balance: Double { savedTotal - ticketPrice }
}

// MARK: - Saison-Logik

enum SeasonManager {

    private static let archiveKey = "archivedSeasons"

    static var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Vienna") ?? .current
        return cal
    }

    /// A stored start is a ticket season, not an instruction to count an expired ticket forever.
    static func resolvedStart(timestamp: Double, now: Date = Date()) -> Date {
        let actual = seasonStart(containing: now)
        guard timestamp > 0 else { return actual }
        return max(actual, seasonStart(containing: Date(timeIntervalSince1970: timestamp)))
    }

    static func nextStart(for start: Date) -> Date {
        calendar.date(byAdding: .year, value: 1, to: start) ?? start
    }

    static func contains(_ date: Date, start: Date) -> Bool {
        date >= start && date < nextStart(for: start)
    }

    /// Keep the explicitly configured old season available for manual archiving.
    static func startToArchive(settings: AppSettings) -> Date {
        let ts = settings.seasonStartTimestamp
        return ts > 0 ? seasonStart(containing: Date(timeIntervalSince1970: ts))
                      : currentStart(settings: settings)
    }

    /// Beginn der Saison, in der ein Datum liegt (1. Oktober).
    static func seasonStart(containing date: Date) -> Date {
        let cal = calendar
        let comps = cal.dateComponents([.year, .month], from: date)
        let year = (comps.month ?? 1) >= 10 ? (comps.year ?? 2026) : (comps.year ?? 2026) - 1
        return cal.date(from: DateComponents(year: year, month: 10, day: 1)) ?? date
    }

    /// Ende der Saison (30. September, Tagesende).
    static func seasonEnd(for start: Date) -> Date {
        return Date(timeIntervalSinceReferenceDate: nextStart(for: start).timeIntervalSinceReferenceDate.nextDown)
    }

    /// Beschriftung wie "2026/27".
    static func label(for start: Date) -> String {
        let cal = calendar
        let y = cal.component(.year, from: start)
        return String(format: "%d/%02d", y, (y + 1) % 100)
    }

    /// Saisonstart ohne AppSettings – für Modell-Eigenschaften, die keinen
    /// Zugriff auf die Umgebung haben. Liest denselben Wert aus den
    /// App-Einstellungen, den `currentStart(settings:)` verwendet.
    static var currentStartStored: Date {
        let ts = UserDefaults.standard.double(forKey: "seasonStart")
        return resolvedStart(timestamp: ts)
    }

    /// Liegt ein Datum in der laufenden Saison? (ohne AppSettings)
    static func isInCurrentSeason(_ date: Date) -> Bool {
        let start = currentStartStored
        return contains(date, start: start)
    }

    /// Aktuelle Ticket-Saison; ein veralteter gespeicherter Start wird automatisch überholt.
    static func currentStart(settings: AppSettings) -> Date {
        resolvedStart(timestamp: settings.seasonStartTimestamp)
    }

    /// Liegt ein Datum in der laufenden Saison?
    static func isInCurrentSeason(_ date: Date, settings: AppSettings) -> Bool {
        let start = currentStart(settings: settings)
        return contains(date, start: start)
    }

    // MARK: Archiv

    static func archived() -> [ArchivedSeason] {
        guard let data = UserDefaults.standard.data(forKey: archiveKey),
              let list = try? JSONDecoder().decode([ArchivedSeason].self, from: data)
        else { return [] }
        return list.sorted { $0.start > $1.start }
    }

    private static func save(_ list: [ArchivedSeason]) {
        if let data = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(data, forKey: archiveKey)
        }
    }

    /// Schließt die laufende Saison ab und startet die nächste.
    /// - Parameters:
    ///   - visits: alle erfassten Besuche (zur Momentaufnahme)
    ///   - newPrice: Preis des neuen Tickets (0 = später festlegen)
    @discardableResult
    static func archiveCurrentSeason(visits: [Visit],
                                     settings: AppSettings,
                                     newPrice: Double) -> ArchivedSeason {
        let start = startToArchive(settings: settings)
        let end = seasonEnd(for: start)
        let inSeason = visits.filter { contains($0.date, start: start) }

        let entry = ArchivedSeason(
            label: label(for: start),
            ticketPrice: settings.ticketPrice,
            start: start,
            end: end,
            savedTotal: inSeason.reduce(0) { $0 + $1.savedAmount },
            visitCount: inSeason.count,
            archivedAt: Date())

        var list = archived().filter { $0.label != entry.label }   // nicht doppelt
        list.append(entry)
        save(list)

        // Neue Saison beginnt am Tag nach dem Ende der alten
        settings.seasonStartTimestamp = max(nextStart(for: start), seasonStart(containing: Date())).timeIntervalSince1970
        settings.ticketPrice = newPrice
        return entry
    }

    /// Einen archivierten Eintrag hinzufügen (z. B. beim Import).
    /// Vorhandene Saisonen mit gleicher Bezeichnung bleiben unverändert.
    static func addArchived(_ season: ArchivedSeason) {
        var list = archived()
        guard !list.contains(where: { $0.label == season.label }) else { return }
        list.append(season)
        save(list)
    }

    /// Ein Archiv-Eintrag entfernen (falls versehentlich abgeschlossen).
    static func remove(_ season: ArchivedSeason) {
        save(archived().filter { $0.id != season.id })
    }
}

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


var passed = 0
func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    precondition(condition(), message); passed += 1
}
func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
    SeasonManager.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
}
let oct = date(2026,10,1,0)
let previous = date(2025,10,1,0)
let end = SeasonManager.seasonEnd(for: previous)
check(SeasonManager.seasonStart(containing: date(2026,9,30)) == previous, "September is the old ticket")
check(SeasonManager.seasonStart(containing: oct) == oct, "October starts the new ticket")
check(SeasonManager.contains(end, start: previous), "Final representable instant belongs to old ticket")
check(!SeasonManager.contains(oct, start: previous), "October midnight is excluded from old ticket")
check(SeasonManager.contains(oct, start: oct), "October midnight is included in new ticket")
check(!SeasonManager.contains(end, start: oct), "September never counts on new ticket")
check(SeasonManager.resolvedStart(timestamp: previous.timeIntervalSince1970, now: date(2026,10,6)) == oct, "Stale saved start advances")
check(SeasonManager.resolvedStart(timestamp: 0, now: date(2026,10,6)) == oct, "Unset start advances by date")
check(SeasonManager.label(for: oct) == "2026/27", "Season label")
let records = [Visit(date(2026,9,30),10), Visit(oct,20), Visit(date(2026,10,6),30)]
let current = records.filter { SeasonManager.contains($0.date,start: oct) }
check(current.count == 2, "Current visit count excludes previous ticket")
check(current.reduce(0) { $0 + $1.savedAmount } == 50, "Current sum excludes previous ticket")
check(SeasonManager.seasonStart(containing: date(2028,2,29)) == date(2027,10,1,0), "Leap day")
let pool = Facility(); pool.name = "Freischwimmbad Völser Badl"
pool.openingHours = "Sommersaison (ca. Mai–Sept), siehe Website"
check(!pool.isSuitableForSuggestion(on: date(2026,10,6),maxTemperature: 27), "Warm October still excludes outdoor pool")
check(pool.isSuitableForSuggestion(on: date(2026,7,6),maxTemperature: 26), "Warm July allows outdoor pool")
check(!pool.isSuitableForSuggestion(on: date(2026,7,6),maxTemperature: 14), "Cold summer excludes swimming recommendation")
pool.openingHours = "Sommersaison (Juni–Aug)"
check(!pool.isSuitableForSuggestion(on: date(2026,9,1),maxTemperature: 28), "Explicit August end beats broad summer fallback")
pool.name = "Hallenbad Höttinger Au"; pool.kind = .indoor; pool.season = .yearRound
pool.openingHours = "Ganzjährig - Sommersperre von 4.7. bis 6.9.2026"
check(!pool.isSuitableForSuggestion(on: date(2026,8,1)), "Dated indoor closure")
check(!pool.isSuitableForSuggestion(on: date(2026,9,6)), "Final closure day is inclusive")
check(pool.isSuitableForSuggestion(on: date(2026,9,7)), "Day after closure reopens")
check(pool.isSuitableForSuggestion(on: date(2027,8,1)), "Old dated closure does not repeat next year")
check(pool.isSuitableForSuggestion(on: date(2026,10,6),maxTemperature: 8), "Indoor pool is suitable in cool October")
pool.season = .summer
check(pool.isSuitableForSuggestion(on: date(2026,12,6)), "Indoor name prevents summer-default misclassification")
pool.season = .yearRound; pool.openingHours = "Ganzjährig"
pool.oneEntryPerDay = true; pool.visitsArray = [Visit(date(2026,10,6,8))]
check(!pool.isSuitableForSuggestion(on: date(2026,10,6,12)), "One entry per day respected")
check(pool.isSuitableForSuggestion(on: date(2026,10,7)), "Yesterday's visit does not block today")
let winter = Facility(); winter.name = "Eislaufplatz"; winter.category = .sonstiges; winter.season = .winter
winter.openingHours = "Wintersaison"
check(!winter.isSuitableForSuggestion(on: date(2026,7,6)), "Winter-only venue excluded in July")
check(winter.isSuitableForSuggestion(on: date(2026,12,6)), "Winter venue in December")
check(winter.isSuitableForSuggestion(on: date(2027,2,6)), "Winter range crosses year")
check(SuggestionAvailability.isClosed(hours: "Revision von 20.12.2026 bis 5.1.2027",on: date(2027,1,3)), "Closure crosses year")
check(!SuggestionAvailability.isClosed(hours: "Revision von 20.12.2026 bis 5.1.2027",on: date(2027,1,6)), "Cross-year closure ends")
check(SuggestionAvailability.isClosed(hours: "umbaubedingt bis 2028 geschlossen",on: date(2026,10,6)), "Long construction closure")
print("Passed \(passed) regression checks.")
