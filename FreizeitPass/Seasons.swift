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
