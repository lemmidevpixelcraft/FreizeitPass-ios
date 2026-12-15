//  "https://raw.githubusercontent.com/lemmidevpixelcraft/freizeitpass-data/main/"
//
//  RemoteData.swift
//  FreizeitPass
//
//  Lädt aktualisierte Einrichtungs- und Bonuspartner-Daten aus öffentlichen
//  JSON-Dateien (z. B. GitHub raw). Prüft eine Versionsnummer und führt
//  Aktualisierungen datenschonend zusammen: Nutzer-Änderungen und selbst
//  hinzugefügte Einträge bleiben erhalten.
//
//  ==========================================================================
//  EINRICHTUNG (einmalig durch dich):
//  1. Öffentliches GitHub-Repo anlegen, z. B. "freizeitpass-data".
//  2. Die beiden Dateien facilities.json und bonuspartners.json hochladen
//     (liegen fertig im Lieferordner).
//  3. Die "Raw"-URL einer Datei öffnen (Button "Raw" auf GitHub) und die
//     Basis-URL unten bei `baseURL` eintragen, z. B.:
//     https://raw.githubusercontent.com/DEINNAME/freizeitpass-data/main/
//  4. Zum Aktualisieren später einfach die JSON-Dateien im Repo bearbeiten und
//     die "version" darin erhöhen. Die App zieht die Änderungen automatisch.
//  ==========================================================================
//

import Foundation
import SwiftData
import Combine
import CryptoKit

enum RemoteData {

    // TODO: Hier deine GitHub-raw-Basis-URL eintragen (mit Schrägstrich am Ende).
    // Solange leer, ist die Cloud-Aktualisierung deaktiviert (App nutzt eingebaute Daten).
    static let baseURL = "https://raw.githubusercontent.com/lemmidevpixelcraft/freizeitpass-data/main/"   // z. B. "https://raw.githubusercontent.com/lemmimon/freizeitpass-data/main/"

    static var isConfigured: Bool { !baseURL.isEmpty }

    /// Dekodiert JSON und toleriert häufige Fehler wie ein Komma nach dem letzten
    /// Element (trailing comma), das strenge Parser sonst ablehnen.
    static func decodeTolerant<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            // Versuch: Trailing Commas entfernen und erneut dekodieren
            guard var text = String(data: data, encoding: .utf8) else { throw error }
            // Entfernt Kommas, die direkt vor einer schließenden Klammer stehen
            // (auch mit Whitespace/Zeilenumbrüchen dazwischen).
            let patterns = [",\\s*}": "}", ",\\s*\\]": "]"]
            for (pattern, replacement) in patterns {
                text = text.replacingOccurrences(of: pattern, with: replacement,
                                                 options: .regularExpression)
            }
            guard let cleaned = text.data(using: .utf8) else { throw error }
            return try JSONDecoder().decode(T.self, from: cleaned)
        }
    }

    private static var facilitiesURL: URL? { URL(string: baseURL + "facilities.json") }
    private static var bonusURL: URL? { URL(string: baseURL + "bonuspartners.json") }

    // MARK: - JSON-Modelle (entsprechen den JSON-Dateien)

    struct FacilitiesFile: Codable {
        let version: Int
        let facilities: [FacilityDTO]
    }
    struct FacilityDTO: Codable {
        let name: String
        let category: String
        let address: String
        var lat: Double = 0
        var lon: Double = 0
        var price: Double = 0
        var summerPrice: Double = 0
        var winterPrice: Double = 0
        var season: String = "yearRound"
        var occupancy: String = ""
        var desc: String = ""
        var hours: String = ""
        var notes: String = ""
        var url: String = ""
        var maxEntries: Int = 0
        var timeMin: Int = 0
        var perDay: Bool = false
        var tickets: [TicketDTO] = []
    }
    struct TicketDTO: Codable {
        let name: String
        let price: Double
        var audience: String = "general"
    }

    struct BonusFile: Codable {
        let version: Int
        let partners: [BonusDTO]
    }
    struct BonusDTO: Codable {
        let name: String
        let discount: String
        let detail: String
        let category: String
        var code: String?
        var website: String?
        var address: String?
        var lat: Double?
        var lon: Double?
        var maxUses: Int?
        var locations: [BonusLocation]?
        var locationType: String?
    }

    // MARK: - Öffentliche API

    // Bericht über die Änderungen eines Updates
    struct ChangeReport {
        var added: [String] = []
        var updated: [String] = []
        var removed: [String] = []
        var facilitiesVersion: Int = 0
        var bonusVersion: Int = 0
        var hasChanges: Bool { !added.isEmpty || !updated.isEmpty || !removed.isEmpty }
    }

    /// Prüft im Hintergrund auf neue Daten und führt sie zusammen (leise).
    /// Gibt einen Änderungsbericht zurück (nil, wenn nichts Neues).
    @MainActor
    @discardableResult
    static func checkForUpdates(_ context: ModelContext) async -> ChangeReport? {
        guard isConfigured else { return nil }
        return await runUpdate(context, force: false)
    }

    // Ergebnis einer Vorab-Prüfung (ohne Änderung anzuwenden)
    struct PeekResult {
        var facilitiesAvailable: Int?   // neue Version, falls neuer als installiert
        var bonusAvailable: Int?
        var facilitiesInstalled: Int
        var bonusInstalled: Int
        var hasUpdate: Bool { facilitiesAvailable != nil || bonusAvailable != nil }
    }

    /// Prüft NUR, ob neue Versionen verfügbar sind – ohne etwas zu ändern.
    @MainActor
    static func peekForUpdates() async -> PeekResult {
        let facInstalled = UserDefaults.standard.integer(forKey: "remoteFacilitiesVersion")
        let bonusInstalled = max(BonusData.version, UserDefaults.standard.integer(forKey: "remoteBonusVersion"))
        var result = PeekResult(facilitiesAvailable: nil, bonusAvailable: nil,
                                facilitiesInstalled: facInstalled, bonusInstalled: bonusInstalled)
        guard isConfigured else { return result }

        if let url = facilitiesURL,
           let v = await remoteVersion(FacilitiesFile.self, url: url), v > facInstalled {
            result.facilitiesAvailable = v
        }
        if let url = URL(string: baseURL + "bonuspartners.json"),
           let v = await remoteVersion(BonusFile.self, url: url), v > bonusInstalled {
            result.bonusAvailable = v
        }
        return result
    }

    private static func remoteVersion<T: Decodable>(_ type: T.Type, url: URL) async -> Int? {
        do {
            var req = URLRequest(url: url)
            req.cachePolicy = .reloadIgnoringLocalCacheData
            let (data, _) = try await URLSession.shared.data(for: req)
            let file = try decodeTolerant(T.self, from: data)
            if let f = file as? FacilitiesFile { return f.version }
            if let b = file as? BonusFile { return b.version }
            return nil
        } catch { return nil }
    }

    /// Manuell ausgelöste Aktualisierung (Button in Einstellungen).
    @MainActor
    static func manualRefresh(_ context: ModelContext) async -> ChangeReport? {
        guard isConfigured else { return nil }
        return await runUpdate(context, force: true)
    }

    /// Führt beide Aktualisierungen durch, protokolliert Änderungen und gibt den Bericht zurück.
    @MainActor
    private static func runUpdate(_ context: ModelContext, force: Bool) async -> ChangeReport? {
        var report = ChangeReport()
        if let r = await refreshFacilities(context, force: force) {
            report.added += r.added
            report.updated += r.updated
            report.removed += r.removed
            report.facilitiesVersion = r.facilitiesVersion
        }
        let bonusBefore = BonusStore.shared.partners.count
        let bonusChanged = await BonusStore.shared.refresh(force: force)
        if bonusChanged {
            report.bonusVersion = UserDefaults.standard.integer(forKey: "remoteBonusVersion")
            let diff = BonusStore.shared.partners.count - bonusBefore
            if diff > 0 { report.added.append(String(format: NSLocalizedString("change_bonus_added %d", comment: ""), diff)) }
            else if diff < 0 { report.removed.append(String(format: NSLocalizedString("change_bonus_removed %d", comment: ""), -diff)) }
            else { report.updated.append(NSLocalizedString("change_bonus_updated", comment: "")) }
        }

        guard report.hasChanges else { return force ? report : nil }

        // Änderungsprotokoll speichern
        let log = DataUpdateLog(
            facilitiesVersion: report.facilitiesVersion,
            bonusVersion: report.bonusVersion,
            added: report.added.count, updated: report.updated.count, removed: report.removed.count,
            addedNames: report.added.joined(separator: "\n"),
            updatedNames: report.updated.joined(separator: "\n"),
            removedNames: report.removed.joined(separator: "\n"))
        context.insert(log)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "lastDataUpdate")
        try? context.save()
        return report
    }

    // MARK: - Einrichtungen

    @discardableResult
    @MainActor
    static func refreshFacilities(_ context: ModelContext, force: Bool) async -> ChangeReport? {
        guard let url = facilitiesURL else { return nil }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            let file = try decodeTolerant(FacilitiesFile.self, from: data)

            let installed = UserDefaults.standard.integer(forKey: "remoteFacilitiesVersion")
            guard force || file.version > installed else { return nil }

            var report = mergeFacilities(file.facilities, into: context)
            report.facilitiesVersion = file.version
            UserDefaults.standard.set(file.version, forKey: "remoteFacilitiesVersion")
            // Last-Modified der JSON von GitHub merken (falls vorhanden)
            if let http = response as? HTTPURLResponse,
               let lm = http.value(forHTTPHeaderField: "Last-Modified") {
                UserDefaults.standard.set(lm, forKey: "facilitiesLastModified")
            }
            return report
        } catch {
            return nil
        }
    }

    /// Führt Remote-Einrichtungen mit der lokalen DB zusammen.
    /// - Neue Einträge (nach Name) werden eingefügt.
    /// - Vorhandene, NICHT vom Nutzer geänderte Einträge werden aktualisiert.
    /// - Vom Nutzer geänderte (isUserEdited) oder hinzugefügte (isUserAdded) bleiben.
    /// - Aus der JSON entfernte eingebaute Einträge werden gelöscht – ABER nur,
    ///   wenn keine Besuche dranhängen und sie nicht vom Nutzer bearbeitet wurden.
    @MainActor
    private static func mergeFacilities(_ remote: [FacilityDTO], into context: ModelContext) -> ChangeReport {
        var report = ChangeReport()
        let existing = (try? context.fetch(FetchDescriptor<Facility>())) ?? []
        var byKey: [String: Facility] = [:]
        for f in existing where !f.isUserAdded {
            let key = f.seedKey.isEmpty ? f.name : f.seedKey
            byKey[key] = f
        }
        let remoteKeys = Set(remote.map { $0.name })

        // Einfügen / Aktualisieren
        for dto in remote {
            let cat = Category.from(dto.category)
            if let current = byKey[dto.name] {
                if current.isUserEdited { continue }   // Nutzer-Änderung behalten
                let changed = differs(current, from: dto, category: cat)
                apply(dto, to: current, category: cat, context: context)
                if changed { report.updated.append(dto.name) }   // nur echte Änderungen protokollieren
            } else {
                let f = Facility(name: dto.name, category: cat, latitude: dto.lat, longitude: dto.lon,
                                 address: dto.address, normalPrice: dto.price,
                                 maxFreeEntries: dto.maxEntries, timeLimitMinutes: dto.timeMin,
                                 oneEntryPerDay: dto.perDay, notes: dto.notes, websiteURL: dto.url)
                apply(dto, to: f, category: cat, context: context, isNew: true)
                context.insert(f)
                report.added.append(dto.name)
            }
        }

        // Sicheres Löschen: eingebaute Einträge, die nicht mehr in der JSON sind
        for f in existing where !f.isUserAdded {
            let key = f.seedKey.isEmpty ? f.name : f.seedKey
            if remoteKeys.contains(key) { continue }         // noch in JSON
            if f.isUserEdited || f.isFavorite { continue }                    // Nutzer-Änderung -> behalten
            if !f.visitsArray.isEmpty { continue }            // Besuche dran -> behalten (Historie)
            context.delete(f)
            report.removed.append(f.name)
        }

        try? context.save()
        return report
    }

    /// Prüft, ob sich ein eingebauter Eintrag gegenüber der JSON tatsächlich unterscheidet.
    @MainActor
    private static func differs(_ f: Facility, from dto: FacilityDTO, category: Category) -> Bool {
        if f.categoryRaw != category.rawValue { return true }
        if f.address != dto.address { return true }
        if abs(f.latitude - dto.lat) > 0.00001 || abs(f.longitude - dto.lon) > 0.00001 { return true }
        if f.openingHours != dto.hours { return true }
        if f.notes != dto.notes { return true }
        if f.websiteURL != dto.url { return true }
        if f.occupancyURL != dto.occupancy { return true }
        if f.facilityDescription != dto.desc { return true }
        if f.seasonRaw != (dto.season) { return true }
        if f.maxFreeEntries != dto.maxEntries { return true }
        if f.timeLimitMinutes != dto.timeMin { return true }
        if f.oneEntryPerDay != dto.perDay { return true }
        if tariffsDiffer(f, from: dto) { return true }
        return false
    }



    @MainActor
    private static func tariffsDiffer(_ facility: Facility, from dto: FacilityDTO) -> Bool {
        let existing = facility.tariffsArray.map {
            TariffPresentation.Signature(name: $0.name, price: $0.price, audience: $0.audience.rawValue)
        }
        let incoming = dto.tickets.map {
            TariffPresentation.Signature(name: $0.name, price: $0.price,
                                         audience: (Audience(rawValue: $0.audience) ?? .general).rawValue)
        }
        return TariffPresentation.signatures(existing) != TariffPresentation.signatures(incoming)
    }

    @MainActor
    private static func apply(_ dto: FacilityDTO, to f: Facility, category: Category,
                             context: ModelContext, isNew: Bool = false) {
        f.name = dto.name
        f.categoryRaw = category.rawValue
        f.latitude = dto.lat; f.longitude = dto.lon
        f.address = dto.address
        f.openingHours = dto.hours
        f.normalPrice = dto.price
        f.summerPrice = dto.summerPrice
        f.winterPrice = dto.winterPrice
        f.notes = dto.notes
        f.websiteURL = dto.url
        f.occupancyURL = dto.occupancy
        f.seasonRaw = FacilitySeason(rawValue: dto.season)?.rawValue ?? FacilitySeason.yearRound.rawValue
        f.facilityDescription = dto.desc
        f.maxFreeEntries = dto.maxEntries
        f.timeLimitMinutes = dto.timeMin
        f.oneEntryPerDay = dto.perDay
        f.seedKey = dto.name

        // Preserve existing SwiftData identities when the tariff data did not change.
        if tariffsDiffer(f, from: dto) {
            if let old = f.tariffs { for t in old { context.delete(t) } }
            f.tariffs = dto.tickets.map {
                FacilityTariff(name: $0.name, price: $0.price,
                               audience: Audience(rawValue: $0.audience) ?? .general, facility: f)
            }
        }
    }
}

// MARK: - Bonuspartner-Store (im Speicher, mit Remote-Nachladen)

@MainActor
final class BonusStore: ObservableObject {
    static let shared = BonusStore()

    @Published var partners: [BonusPartner] = BonusData.all
    private var activeVersion: Int = BonusData.version

    private let cacheURL: URL = {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("bonuspartners.json")
    }()

    init() {
        loadFromCache()
    }

    /// Kategorien der aktuell geladenen Partner (für die Filterleiste).
    var categories: [String] {
        Array(Set(partners.map { $0.category })).sorted()
    }

    private func loadFromCache() {
        guard let data = try? Data(contentsOf: cacheURL),
              let file = try? RemoteData.decodeTolerant(RemoteData.BonusFile.self, from: data),
              file.version >= BonusData.version, !file.partners.isEmpty else { return }
        partners = file.partners.map(Self.toPartner)
        activeVersion = file.version
    }

    @discardableResult
    func refresh(force: Bool) async -> Bool {
        guard RemoteData.isConfigured,
              let url = URL(string: RemoteData.baseURL + "bonuspartners.json") else { return false }
        do {
            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalCacheData   // immer frisch von GitHub
            let (data, _) = try await URLSession.shared.data(for: request)
            let file = try RemoteData.decodeTolerant(RemoteData.BonusFile.self, from: data)

            // A stale server/cache must not replace the corrected bundled locations.
            guard file.version >= activeVersion, !file.partners.isEmpty else { return false }
            let installedVersion = activeVersion
            // Detect coordinate edits even when byte count and partner count stay the same.
            let newHash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            let installedHash = UserDefaults.standard.string(forKey: "remoteBonusContentHash")

            let isNewer = file.version > installedVersion
            let contentChanged = newHash != installedHash

            // Laden, wenn: erzwungen, neuere Version, ODER Inhalt hat sich geändert.
            guard force || isNewer || contentChanged else { return false }

            partners = file.partners.map(Self.toPartner)
            activeVersion = file.version
            try? data.write(to: cacheURL)
            UserDefaults.standard.set(file.version, forKey: "remoteBonusVersion")
            UserDefaults.standard.set(newHash, forKey: "remoteBonusContentHash")
            // Echte Änderung für die Meldung: neue Version ODER geänderter Inhalt
            return isNewer || contentChanged
        } catch {
            return false
        }
    }

    private static func toPartner(_ d: RemoteData.BonusDTO) -> BonusPartner {
        BonusPartner(name: d.name, discount: d.discount, detail: d.detail,
                     category: d.category, code: d.code, website: d.website,
                     address: d.address, lat: d.lat, lon: d.lon, maxUses: d.maxUses ?? 0,
                     locations: d.locations, locationType: d.locationType)
    }
}
