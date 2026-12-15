//
//  Settings.swift
//  FreizeitPass
//

import SwiftUI
import Combine

@MainActor
final class AppSettings: ObservableObject {
    @Published private(set) var seasonReferenceDate = Date()
    func refreshSeason() { seasonReferenceDate = Date() }

    private let kv = NSUbiquitousKeyValueStore.default

    @Published var ticketPrice: Double { didSet { persist("ticketPrice", ticketPrice) } }
    @Published var seasonStartTimestamp: Double { didSet { persist("seasonStart", seasonStartTimestamp) } }
    @Published var isPro: Bool { didSet { persist("isPro", isPro) } }
    @Published var mapStyleRaw: String { didSet { persist("mapStyle", mapStyleRaw) } }
    @Published var themeId: String { didSet { persist("themeId", themeId) } }
    @Published var languageCode: String { didSet { persist("languageCode", languageCode); applyLanguage() } }
    // "system" | "light" | "dark"
    @Published var appearance: String { didSet { persist("appearance", appearance) } }
    // "all" | "summer" | "winter"
    @Published var seasonFilter: String { didSet { persist("seasonFilter", seasonFilter) } }
    @Published var bonusFavoriteNames: [String] { didSet { persist("bonusFavoriteNames", bonusFavoriteNames) } }
    @Published var userName: String { didSet { persist("userName", userName) } }
    @Published var notificationsEnabled: Bool { didSet { persist("notificationsEnabled", notificationsEnabled) } }
    @Published var tripRemindersEnabled: Bool { didSet { persist("tripRemindersEnabled", tripRemindersEnabled) } }
    @Published var morningTipEnabled: Bool { didSet { persist("morningTipEnabled", morningTipEnabled) } }
    @Published var morningTipHour: Int { didSet { persist("morningTipHour", morningTipHour) } }
    @Published var morningTipMinute: Int { didSet { persist("morningTipMinute", morningTipMinute) } }
    // Uhrzeit für die Ausflugs-Erinnerung (Standard: 1 Std. vorher nicht möglich,
    // da nur Datum bekannt – daher feste Tageszeit, morgens)
    @Published var tripReminderHour: Int { didSet { persist("tripReminderHour", tripReminderHour) } }
    @Published var tripReminderMinute: Int { didSet { persist("tripReminderMinute", tripReminderMinute) } }

    init() {
        let d = UserDefaults.standard
        self.ticketPrice = d.object(forKey: "ticketPrice") as? Double ?? 0
        self.seasonStartTimestamp = d.object(forKey: "seasonStart") as? Double ?? 0
        self.isPro = d.object(forKey: "isPro") as? Bool ?? false
        self.mapStyleRaw = d.object(forKey: "mapStyle") as? String ?? "standard"
        self.themeId = d.object(forKey: "themeId") as? String ?? "alpine"
        self.languageCode = d.object(forKey: "languageCode") as? String ?? "system"
        self.appearance = d.object(forKey: "appearance") as? String ?? "system"
        self.seasonFilter = d.object(forKey: "seasonFilter") as? String ?? "all"
        self.bonusFavoriteNames = d.stringArray(forKey: "bonusFavoriteNames") ?? []
        self.userName = d.object(forKey: "userName") as? String ?? ""
        self.notificationsEnabled = d.object(forKey: "notificationsEnabled") as? Bool ?? false
        // Migration: falls alt aktiviert war, beide neuen Schalter übernehmen
        let legacyOn = d.object(forKey: "notificationsEnabled") as? Bool ?? false
        self.tripRemindersEnabled = d.object(forKey: "tripRemindersEnabled") as? Bool ?? legacyOn
        self.morningTipEnabled = d.object(forKey: "morningTipEnabled") as? Bool ?? legacyOn
        self.morningTipHour = d.object(forKey: "morningTipHour") as? Int ?? 7
        self.morningTipMinute = d.object(forKey: "morningTipMinute") as? Int ?? 30
        self.tripReminderHour = d.object(forKey: "tripReminderHour") as? Int ?? 8
        self.tripReminderMinute = d.object(forKey: "tripReminderMinute") as? Int ?? 0

        // Beim allerersten Start die Saison aus dem Datum ableiten, damit nicht
        // im Hochsommer Eislauf-Tipps erscheinen (danach entscheidet der Nutzer).
        if d.object(forKey: "didAutoSeason") == nil {
            let month = Calendar.current.component(.month, from: Date())
            switch month {
            case 5...9:  self.seasonFilter = "summer"
            case 12, 1, 2, 3: self.seasonFilter = "winter"
            default:     self.seasonFilter = "all"
            }
            d.set(true, forKey: "didAutoSeason")
        }

        kv.synchronize()
        // Einmalige Bereinigung: alten Pro-Status aus iCloud entfernen, damit ein
        // hängengebliebener Testkauf nicht wieder synchronisiert wird.
        if kv.object(forKey: "isPro") != nil {
            kv.removeObject(forKey: "isPro"); kv.synchronize()
        }
        applyFromCloud()
        NotificationCenter.default.addObserver(
            self, selector: #selector(cloudChanged(_:)),
            name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: kv)
    }

    private func persist(_ key: String, _ value: Any) {
        UserDefaults.standard.set(value, forKey: key)
        // isPro NICHT über iCloud synchronisieren – der Pro-Status kommt allein
        // aus StoreKit (Transaction.currentEntitlements). Sonst „klebt" ein alter
        // Testkauf in der iCloud und schaltet Pro auf jedem Gerät wieder frei.
        if key != "isPro" {
            kv.set(value, forKey: key); kv.synchronize()
        }
    }

    private func applyFromCloud() {
        if kv.object(forKey: "ticketPrice") != nil { let v = kv.double(forKey: "ticketPrice"); if v != ticketPrice { ticketPrice = v } }
        if kv.object(forKey: "seasonStart") != nil { let v = kv.double(forKey: "seasonStart"); if v != seasonStartTimestamp { seasonStartTimestamp = v } }
        // isPro bewusst NICHT aus iCloud lesen (kommt aus StoreKit).
        if let v = kv.string(forKey: "mapStyle"), v != mapStyleRaw { mapStyleRaw = v }
        if let v = kv.string(forKey: "themeId"), v != themeId { themeId = v }
        if let v = kv.string(forKey: "languageCode"), v != languageCode { languageCode = v }
        if let v = kv.string(forKey: "appearance"), v != appearance { appearance = v }
        if let v = kv.string(forKey: "seasonFilter"), v != seasonFilter { seasonFilter = v }
        if let v = kv.array(forKey: "bonusFavoriteNames") as? [String], v != bonusFavoriteNames { bonusFavoriteNames = v }
        if let v = kv.string(forKey: "userName"), v != userName { userName = v }
    }

    @objc private func cloudChanged(_ note: Notification) { Task { @MainActor in applyFromCloud() } }

    private func applyLanguage() {
        if languageCode == "system" {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.set([languageCode], forKey: "AppleLanguages")
        }
    }

    // Für .preferredColorScheme
    var colorScheme: ColorScheme? {
        switch appearance {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    static func bonusFavoriteKey(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    func isBonusFavorite(_ name: String) -> Bool {
        let key = Self.bonusFavoriteKey(name)
        return bonusFavoriteNames.contains { Self.bonusFavoriteKey($0) == key }
    }

    func toggleBonusFavorite(_ name: String) {
        if isBonusFavorite(name) {
            let key = Self.bonusFavoriteKey(name)
            bonusFavoriteNames.removeAll { Self.bonusFavoriteKey($0) == key }
        } else {
            bonusFavoriteNames.append(name)
        }
    }

    func addBonusFavorites(_ names: [String]) {
        var keys = Set(bonusFavoriteNames.map { Self.bonusFavoriteKey($0) })
        let additions = names.filter {
            let key = Self.bonusFavoriteKey($0)
            return !key.isEmpty && keys.insert(key).inserted
        }
        if !additions.isEmpty { bonusFavoriteNames.append(contentsOf: additions) }
    }

    var seasonStart: Date {
        get { SeasonManager.currentStart(settings: self) }
        set { seasonStartTimestamp = SeasonManager.seasonStart(containing: newValue).timeIntervalSince1970 }
    }
}
