//
//  Models.swift
//  FreizeitPass
//

import Foundation
import SwiftData
import SwiftUI

enum Category: String, Codable, CaseIterable, Identifiable {
    case bergbahn = "Bergbahn"
    case schwimmbad = "Schwimmbad"
    case eislaufen = "Eislaufen"
    case museum = "Museum / Kultur"
    //case sauna = "Sauna"
    case sonstiges = "Sonstiges"
    var id: String { rawValue }

    /// Akzeptiert sowohl die Enum-Rohwerte ("Bergbahn") als auch die JSON-Keys
    /// ("bergbahn", "schwimmbad", "eislaufen", "museum", "sauna", ...).
    static func from(_ raw: String) -> Category {
        if let c = Category(rawValue: raw) { return c }   // exakter Rohwert
        switch raw.lowercased() {
        case "bergbahn", "cablecar", "lift": return .bergbahn
        case "schwimmbad", "pool", "swimming": return .schwimmbad
        case "eislaufen", "ice", "iceskating": return .eislaufen
        case "museum", "museum / kultur", "kultur", "culture": return .museum
      //  case "sauna", "spa": return .sauna
        default: return .sonstiges
        }
    }
    var symbol: String {
        switch self {
        case .bergbahn: return "mountain.2.fill"
        case .schwimmbad: return "figure.pool.swim"
        case .eislaufen: return "snowflake"
        case .museum: return "building.columns.fill"
      //  case .sauna: return "humidity.fill"
        case .sonstiges: return "star.fill"
        }
    }
}

// Saison für die Preis-Vorauswahl
enum Season {
    case summer, winter
    static var current: Season {
        let m = Calendar.current.component(.month, from: Date())
        return (m >= 5 && m <= 10) ? .summer : .winter
    }
}


// Saison-Zuordnung einer Einrichtung (für den Sommer/Winter-Filter)
enum FacilitySeason: String, Codable, CaseIterable, Identifiable {
    case yearRound = "yearRound"
    case summer = "summer"
    case winter = "winter"
    var id: String { rawValue }
}

@Model
final class Facility {
    var name: String = ""
    var categoryRaw: String = ""
    var latitude: Double = 0
    var longitude: Double = 0
    var address: String = ""
    var openingHours: String = ""
    var normalPrice: Double = 0   // allgemeiner/Standardpreis (Fallback)
    var summerPrice: Double = 0    // 0 = nicht gesetzt
    var winterPrice: Double = 0    // 0 = nicht gesetzt
    var notes: String = ""
    var websiteURL: String = ""
    var occupancyURL: String = ""        // optionale Auslastungs-Seite
    var seasonRaw: String = "yearRound"  // FacilitySeason
    var facilityDescription: String = "" // z.B. "Hallenbad mit 3 Becken, unbeheizt"
    @Attribute(.externalStorage) var photoData: Data?  // eigenes Foto (rechtlich sauber)

    // Persistenz-Steuerung für Seed-Updates:
    var isFavorite: Bool = false      // additive default for existing SwiftData / CloudKit stores
    var isUserAdded: Bool = false    // vom Nutzer manuell angelegt -> nie durch Seed überschreiben/löschen
    var isUserEdited: Bool = false   // eingebauter Eintrag, aber vom Nutzer geändert -> Änderungen behalten
    var seedKey: String = ""         // stabiler Schlüssel eingebauter Einträge (für Abgleich bei Updates)

    var maxFreeEntries: Int = 0
    var timeLimitMinutes: Int = 0
    var oneEntryPerDay: Bool = false

    @Relationship(deleteRule: .cascade, inverse: \Visit.facility)
    var visits: [Visit]?

    @Relationship(deleteRule: .cascade, inverse: \FacilityTariff.facility)
    var tariffs: [FacilityTariff]?

    var tariffsArray: [FacilityTariff] {
        (tariffs ?? []).sorted { $0.price > $1.price }
    }

    init(name: String, category: Category, latitude: Double, longitude: Double,
         address: String = "", openingHours: String = "", normalPrice: Double = 0,
         maxFreeEntries: Int = 0, timeLimitMinutes: Int = 0, oneEntryPerDay: Bool = false,
         notes: String = "", websiteURL: String = "") {
        self.name = name
        self.categoryRaw = category.rawValue
        self.latitude = latitude
        self.longitude = longitude
        self.address = address
        self.openingHours = openingHours
        self.normalPrice = normalPrice
        self.maxFreeEntries = maxFreeEntries
        self.timeLimitMinutes = timeLimitMinutes
        self.oneEntryPerDay = oneEntryPerDay
        self.notes = notes
        self.websiteURL = websiteURL
    }

    var category: Category {
        get { Category(rawValue: categoryRaw) ?? .sonstiges }
        set { categoryRaw = newValue.rawValue }
    }

    var season: FacilitySeason {
        get { FacilitySeason(rawValue: seasonRaw) ?? .yearRound }
        set { seasonRaw = newValue.rawValue }
    }

    // Standard-Saison aus Kategorie ableiten
    static func defaultSeason(for c: Category) -> FacilitySeason {
        switch c {
        case .eislaufen: return .winter
        case .schwimmbad: return .summer
        default: return .yearRound
        }
    }

    // Soll die Einrichtung beim aktuellen Filter angezeigt werden?
    func matches(filter: String) -> Bool {
        switch filter {
        case "summer": return season == .summer || season == .yearRound
        case "winter": return season == .winter || season == .yearRound
        default: return true
        }
    }

    var visitsArray: [Visit] { visits ?? [] }
    var totalSaved: Double { currentSeasonVisits.reduce(0) { $0 + $1.savedAmount } }

    // Preis für eine Saison (Fallback auf normalPrice)
    func price(for season: Season) -> Double {
        switch season {
        case .summer: return summerPrice > 0 ? summerPrice : normalPrice
        case .winter: return winterPrice > 0 ? winterPrice : normalPrice
        }
    }
    var hasSeasonalPrices: Bool { summerPrice > 0 || winterPrice > 0 }
    var hasCoordinates: Bool { latitude != 0 || longitude != 0 }

    /// Besuche der laufenden Saison. Grundlage für alle Limit-Anzeigen –
    /// sonst würden Besuche vergangener Saisonen mitzählen und eine
    /// Einrichtung wäre dauerhaft „aufgebraucht".
    var currentSeasonVisits: [Visit] {
        visitsArray.filter { SeasonManager.isInCurrentSeason($0.date) }
    }

    var remainingFreeEntries: Int? {
        maxFreeEntries == 0 ? nil : max(0, maxFreeEntries - currentSeasonVisits.count)
    }
    /// Besuche der laufenden Saison (1.10.–30.9.). Wichtig für Limits wie
    /// „3 Zutritte pro Saison" – sonst würden alte Jahre mitgezählt.
    func visitsInSeason(start: Date, end: Date) -> [Visit] {
        visitsArray.filter { $0.date >= start && $0.date <= end }
    }

    /// Limit erreicht – gezählt wird nur die laufende Saison.
    func hasReachedLimit(seasonStart: Date, seasonEnd: Date) -> Bool {
        guard maxFreeEntries > 0 else { return false }
        return visitsInSeason(start: seasonStart, end: seasonEnd).count >= maxFreeEntries
    }

    /// Limit erreicht – zählt NUR die laufende Saison.
    var hasReachedLimit: Bool {
        guard maxFreeEntries > 0 else { return false }
        return currentSeasonVisits.count >= maxFreeEntries
    }

    var limitSummary: [String] {
        var out: [String] = []
        if maxFreeEntries > 0 {
            out.append(String(format: NSLocalizedString("limit_entries_used %d %d", comment: ""), currentSeasonVisits.count, maxFreeEntries))
        }
        if timeLimitMinutes > 0 {
            if timeLimitMinutes % 60 == 0 {
                out.append(String(format: NSLocalizedString("limit_time_hours %d", comment: ""), timeLimitMinutes / 60))
            } else {
                out.append(String(format: NSLocalizedString("limit_time_hours_f %@", comment: ""), String(format: "%.1f", Double(timeLimitMinutes) / 60.0)))
            }
        }
        if oneEntryPerDay { out.append(NSLocalizedString("limit_one_per_day", comment: "")) }
        return out
    }
}

@Model
final class Visit {
    var date: Date = Date.now
    var companions: String = ""
    var savedAmount: Double = 0
    // Included in savedAmount; default zero preserves previous visits.
    var parkingSavedAmount: Double = 0
    @Attribute(.externalStorage) var photoData: Data?
    var facility: Facility?

    var weatherCode: Int?
    var weatherTempMax: Double?
    var weatherTempMin: Double?
    var weatherPrecip: Double?
    var weatherFetched: Bool = false

    // Namen der Ticket-Profile, die bei diesem Besuch dabei waren (kommagetrennt)
    var profileNames: String = ""
    // Pro Profil die gesparte Summe, Format "Profil=Betrag" je Zeile (für exakte Pro-Person-Ersparnis)
    var profileSavings: String = ""

    init(date: Date = .now, companions: String = "", savedAmount: Double = 0,
         photoData: Data? = nil, facility: Facility? = nil, parkingSavedAmount: Double = 0) {
        self.date = date
        self.companions = companions
        self.savedAmount = savedAmount
        self.parkingSavedAmount = VisitSavings.parking(total: savedAmount, parking: parkingSavedAmount)
        self.photoData = photoData
        self.facility = facility
    }
    var admissionSavedAmount: Double { VisitSavings.admission(total: savedAmount, parking: parkingSavedAmount) }
    var effectiveParkingSavedAmount: Double { VisitSavings.parking(total: savedAmount, parking: parkingSavedAmount) }

    var hasWeather: Bool { weatherCode != nil }

    var profileList: [String] {
        VisitSavings.normalizedProfileNames(profileNames.split(separator: ",").map { String($0) })
    }

    func includesProfile(named name: String) -> Bool {
        profileList.contains(VisitSavings.normalizedProfileName(name))
    }

    // gespeicherte Pro-Profil-Beträge als Dictionary
    var profileSavingsMap: [String: Double] {
        VisitSavings.decodeAdmissionShares(profileSavings)
    }
    var resolvedProfileAdmissionSavings: [String: Double] {
        VisitSavings.resolvedAdmissionShares(total: savedAmount, parking: effectiveParkingSavedAmount,
                                            names: profileList, stored: profileSavingsMap)
    }
    // gesparte Summe für ein bestimmtes Profil (Pro-Profil-Wert, sonst gleichmäßig aufgeteilt)
    func saved(for profileName: String) -> Double {
        VisitSavings.profileAmount(name: profileName, names: profileList, admissionShares: profileSavingsMap,
                                   total: savedAmount, parking: effectiveParkingSavedAmount)
    }
}


// Geplanter / vergangener Ausflug (Ausflugskalender)
@Model
final class Trip {
    var date: Date = Date.now
    var facilityName: String = ""
    var facilityLat: Double = 0
    var facilityLon: Double = 0
    var categoryRaw: String = ""
    var note: String = ""
    var createdAt: Date = Date.now
    // Wetter zum Planungszeitpunkt (Snapshot)
    var weatherCode: Int?
    var weatherTempMax: Double?
    var weatherTempMin: Double?
    var weatherPrecip: Double?
    // Notification eingeplant?
    var reminderScheduled: Bool = false
    var reminderIdentifier: String = ""

    init(date: Date, facilityName: String, facilityLat: Double = 0, facilityLon: Double = 0,
         categoryRaw: String = "Sonstiges", note: String = "", createdAt: Date = .now) {
        self.date = date
        self.facilityName = facilityName
        self.facilityLat = facilityLat
        self.facilityLon = facilityLon
        self.categoryRaw = categoryRaw
        self.note = note
        self.createdAt = createdAt
    }

    var category: Category { Category(rawValue: categoryRaw) ?? .sonstiges }
    var isPast: Bool { date < Calendar.current.startOfDay(for: .now) }
    var isToday: Bool { Calendar.current.isDateInToday(date) }
    var hasWeather: Bool { weatherCode != nil }
}

// Personengruppe eines Tarifs / Profils
enum Audience: String, CaseIterable, Codable {
    case adult, youth, child, senior, general

    var labelKey: LocalizedStringKey {
        switch self {
        case .adult: return "aud_adult"
        case .youth: return "aud_youth"
        case .child: return "aud_child"
        case .senior: return "aud_senior"
        case .general: return "aud_general"
        }
    }
    var symbol: String {
        switch self {
        case .adult: return "person.fill"
        case .youth: return "figure.walk"
        case .child: return "figure.child"
        case .senior: return "figure.roll"
        case .general: return "person.2.fill"
        }
    }
    // Heuristik: Tarifname -> Personengruppe (für Seed-Daten ohne explizite Angabe)
    static func detect(from name: String) -> Audience {
        let n = name.lowercased()
        if n.contains("kind") || n.contains("child") { return .child }
        if n.contains("jugend") || n.contains("youth") || n.contains("teen") { return .youth }
        if n.contains("senior") || n.contains("pension") { return .senior }
        if n.contains("erwachsen") || n.contains("adult") { return .adult }
        return .general
    }
}

// Einzel-Tarif einer Einrichtung (z.B. "Tagesticket Ski" = 65 €)
@Model
final class FacilityTariff {
    var name: String = ""
    var price: Double = 0
    var audienceRaw: String = "general"
    var facility: Facility?

    init(name: String, price: Double, audience: Audience? = nil, facility: Facility? = nil) {
        self.name = name
        self.price = price
        self.audienceRaw = (audience ?? Audience.detect(from: name)).rawValue
        self.facility = facility
    }

    var audience: Audience { Audience(rawValue: audienceRaw) ?? .general }
}

// Ein Freizeitticket-Profil (z.B. "Erwachsener", "Kind 1") mit eigenem Preis + Amortisation
@Model
final class TicketProfile {
    var name: String = ""
    var price: Double = 0
    var colorHex: String = ""
    var createdAt: Date = Date.now
    var sortIndex: Int = 0
    // Standard-Personengruppe dieses Profils (z.B. Kind 1 -> child)
    var audienceRaw: String = "adult"
    // Optionales Profilbild (Foto). Wenn gesetzt, wird es statt Farbe/Symbol gezeigt.
    @Attribute(.externalStorage) var photoData: Data?
    // Optionales Symbolbild (SF Symbol). Wenn gesetzt (und kein Foto), wird es gezeigt.
    var symbolName: String = ""
    // Pro: Foto des Tickets zur Verlust-Absicherung (Vorderseite / Rückseite / Rechnung)
    @Attribute(.externalStorage) var ticketFrontData: Data?
    @Attribute(.externalStorage) var ticketBackData: Data?
    @Attribute(.externalStorage) var ticketReceiptData: Data?

    init(name: String, price: Double = 0, colorHex: String = "#3B82F6",
         createdAt: Date = .now, sortIndex: Int = 0, audience: Audience = .adult) {
        self.name = VisitSavings.normalizedProfileName(name)
        self.price = price
        self.colorHex = colorHex
        self.createdAt = createdAt
        self.sortIndex = sortIndex
        self.audienceRaw = audience.rawValue
    }

    var audience: Audience { Audience(rawValue: audienceRaw) ?? .adult }
    var hasTicketPhotos: Bool { ticketFrontData != nil || ticketBackData != nil || ticketReceiptData != nil }
}

// Erfasste Nutzung eines Bonuspartners (analog zu Visit, aber für Bonuspartner)
@Model
final class BonusVisit {
    var partnerName: String = ""
    var date: Date = Date.now
    var savedAmount: Double = 0
    var note: String = ""
    @Attribute(.externalStorage) var photoData: Data?

    init(partnerName: String = "", date: Date = .now, savedAmount: Double = 0,
         note: String = "", photoData: Data? = nil) {
        self.partnerName = partnerName
        self.date = date
        self.savedAmount = savedAmount
        self.note = note
        self.photoData = photoData
    }
}

// Protokoll eines Daten-Updates (Änderungsverlauf in den Einstellungen)
@Model
final class DataUpdateLog {
    var date: Date = Date.now
    var facilitiesVersion: Int = 0
    var bonusVersion: Int = 0
    var added: Int = 0
    var updated: Int = 0
    var removed: Int = 0
    // Namen der betroffenen Einträge, je Kategorie (für Detail-Ansicht), zeilenweise
    var addedNames: String = ""
    var updatedNames: String = ""
    var removedNames: String = ""

    init(date: Date = .now, facilitiesVersion: Int = 0, bonusVersion: Int = 0,
         added: Int = 0, updated: Int = 0, removed: Int = 0,
         addedNames: String = "", updatedNames: String = "", removedNames: String = "") {
        self.date = date
        self.facilitiesVersion = facilitiesVersion
        self.bonusVersion = bonusVersion
        self.added = added
        self.updated = updated
        self.removed = removed
        self.addedNames = addedNames
        self.updatedNames = updatedNames
        self.removedNames = removedNames
    }

    var addedList: [String] { addedNames.split(separator: "\n").map(String.init) }
    var updatedList: [String] { updatedNames.split(separator: "\n").map(String.init) }
    var removedList: [String] { removedNames.split(separator: "\n").map(String.init) }
    var hasChanges: Bool { added > 0 || updated > 0 || removed > 0 }
}
