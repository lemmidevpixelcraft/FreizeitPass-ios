//
//  SeedData.swift
//  FreizeitPass
//
//  Vollständiger Seed auf Basis der offiziellen Anlage 1 (Mitglieder & Partner-
//  betriebe des FTT, Stand Aug 2024) + Sommer/Winter-Listen.
//  Adressen korrigiert. Reale Preise (Stand 2025/2026) für verschiedene Ticketarten integriert.
//

import Foundation
import SwiftData

enum SeedData {
    /// Erzwingt eine Aktualisierung der eingebauten Daten auf den neuesten Stand.
    /// Vom Nutzer hinzugefügte Einrichtungen bleiben erhalten; Änderungen an
    /// eingebauten Einträgen werden dabei auf die Standardwerte zurückgesetzt.
    static func forceRefresh(_ context: ModelContext) {
        let existing = (try? context.fetch(FetchDescriptor<Facility>())) ?? []
        // Änderungsmarkierung an eingebauten Einträgen aufheben, damit sie neu befüllt werden
        for f in existing where !f.isUserAdded { f.isUserEdited = false }
        mergeSeed(into: context, existing: existing)
        UserDefaults.standard.set(seedVersion, forKey: "seedVersion")
    }

    // Version der eingebauten Daten. Bei jeder Seed-Aktualisierung erhöhen!
    static let seedVersion = 33

    /// Namen aller aktuell eingebauten Einrichtungen (für die Bereinigung).
    static var currentNames: Set<String> { Set(facilities.map { $0.name }) }

    static func loadIfNeeded(_ context: ModelContext) {
        let defaults = UserDefaults.standard
        let installedVersion = defaults.integer(forKey: "seedVersion")   // 0 = frische Installation
        let existing = (try? context.fetch(FetchDescriptor<Facility>())) ?? []

        // Fall 1: Frische Installation (noch keine Einrichtungen)
        if existing.isEmpty {
            // Achtung CloudKit: Nach einer Neuinstallation ist der Speicher kurz
            // leer, obwohl in der iCloud bereits Daten liegen. Würde hier sofort
            // geseedet, käme später alles ein zweites Mal per Sync herunter.
            // Deshalb: War auf diesem iCloud-Konto schon einmal geseedet, dem
            // Sync ein paar Sekunden Zeit geben und erst dann notfalls seeden.
            let kv = NSUbiquitousKeyValueStore.default
            let alreadySeededInCloud = kv.bool(forKey: "didSeedFacilities")

            if alreadySeededInCloud {
                DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
                    let now = (try? context.fetch(FetchDescriptor<Facility>())) ?? []
                    guard now.isEmpty else { return }   // Sync war erfolgreich
                    for f in facilities { context.insert(f) }
                    try? context.save()
                    defaults.set(seedVersion, forKey: "seedVersion")
                }
                return
            }

            for f in facilities { context.insert(f) }
            try? context.save()
            defaults.set(seedVersion, forKey: "seedVersion")
            kv.set(true, forKey: "didSeedFacilities")
            kv.synchronize()
            return
        }

        // Fall 2: Seed unverändert -> nichts tun
        guard installedVersion != seedVersion else { return }

        // Fall 3: Seed-Update -> intelligent zusammenführen, Nutzerdaten behalten
        mergeSeed(into: context, existing: existing)
        defaults.set(seedVersion, forKey: "seedVersion")
    }

    /// Führt neue/aktualisierte eingebaute Einträge ein, ohne vom Nutzer
    /// hinzugefügte oder geänderte Einrichtungen zu überschreiben.
    private static func mergeSeed(into context: ModelContext, existing: [Facility]) {
        // vorhandene eingebaute Einträge nach seedKey indexieren
        var byKey: [String: Facility] = [:]
        for f in existing where !f.isUserAdded {
            let key = f.seedKey.isEmpty ? f.name : f.seedKey
            byKey[key] = f
        }

        for seed in facilities {
            let key = seed.seedKey
            if let current = byKey[key] {
                // Eintrag existiert schon.
                if current.isUserEdited {
                    // Vom Nutzer geändert -> unverändert lassen (nur seedKey sicherstellen)
                    if current.seedKey.isEmpty { current.seedKey = key }
                    continue
                }
                // Nicht geändert -> mit neuen Seed-Werten aktualisieren (Foto/Besuche bleiben)
                current.name = seed.name
                current.categoryRaw = seed.categoryRaw
                current.latitude = seed.latitude
                current.longitude = seed.longitude
                current.address = seed.address
                current.openingHours = seed.openingHours
                current.normalPrice = seed.normalPrice
                current.summerPrice = seed.summerPrice
                current.winterPrice = seed.winterPrice
                current.notes = seed.notes
                current.websiteURL = seed.websiteURL
                current.occupancyURL = seed.occupancyURL
                current.seasonRaw = seed.seasonRaw
                current.facilityDescription = seed.facilityDescription
                current.maxFreeEntries = seed.maxFreeEntries
                current.timeLimitMinutes = seed.timeLimitMinutes
                current.oneEntryPerDay = seed.oneEntryPerDay
                current.seedKey = key
                // Tarife nur ersetzen, wenn der Nutzer sie nicht angepasst hat: hier
                // konservativ neu setzen (Preise sind der Hauptzweck der Updates)
                if let old = current.tariffs { for t in old { context.delete(t) } }
                current.tariffs = (seed.tariffs ?? []).map {
                    FacilityTariff(name: $0.name, price: $0.price, audience: $0.audience, facility: current)
                }
            } else {
                // Neuer eingebauter Eintrag -> einfügen
                context.insert(seed)
            }
        }
        try? context.save()
    }

    private static func genericDescription(for c: Category) -> String {
        switch c {
        case .bergbahn: return NSLocalizedString("gen_desc_bergbahn", comment: "")
        case .schwimmbad: return NSLocalizedString("gen_desc_schwimmbad", comment: "")
        case .eislaufen: return NSLocalizedString("gen_desc_eislaufen", comment: "")
        case .museum: return NSLocalizedString("gen_desc_museum", comment: "")
        //case .sauna: return NSLocalizedString("gen_desc_sauna", comment: "")
        case .sonstiges: return ""
        }
    }

    // Hilfs-Konstruktor kurz (Erweitert um 'tickets')
    private static func f(_ name: String, _ cat: Category, _ addr: String,
                          lat: Double = 0, lon: Double = 0,
                          price: Double = 0, maxEntries: Int = 0,
                          timeMin: Int = 0, perDay: Bool = false,
                          summerPrice: Double = 0, winterPrice: Double = 0,
                          season: FacilitySeason? = nil, occupancy: String = "",
                          desc: String = "", hours: String = "",
                          notes: String = "", url: String = "",
                          tickets: [String: Double] = [:]) -> Facility {

        let fac = Facility(name: name, category: cat, latitude: lat, longitude: lon,
                           address: addr, normalPrice: price,
                           maxFreeEntries: maxEntries, timeLimitMinutes: timeMin,
                           oneEntryPerDay: perDay, notes: notes, websiteURL: url)
        fac.summerPrice = summerPrice
        fac.winterPrice = winterPrice

        // Bergbahn ohne Sommerpreis -> Winter-Saison; sonst Kategorie-Default
        if let season {
            fac.season = season
        } else if cat == .bergbahn && summerPrice == 0 && winterPrice > 0 {
            fac.season = .winter
        } else {
            fac.season = Facility.defaultSeason(for: cat)
        }

        fac.occupancyURL = occupancy
        fac.facilityDescription = desc.isEmpty ? genericDescription(for: cat) : desc
        fac.openingHours = hours
        fac.seedKey = name   // stabiler Schlüssel für den Abgleich bei Seed-Updates

        // Tarife aus dem Dictionary anlegen und der Einrichtung zuordnen
        var tariffObjects: [FacilityTariff] = []
        for (ticketName, ticketPrice) in tickets {
            tariffObjects.append(FacilityTariff(name: ticketName, price: ticketPrice, facility: fac))
        }
        if !tariffObjects.isEmpty { fac.tariffs = tariffObjects }

        return fac
    }

    static var facilities: [Facility] {
        [
            // ===== BERGBAHNEN =====
            f("Hungerburgbahn (Nordkette)", .bergbahn, "Rennweg 3, 6020 Innsbruck",
              lat: 47.2712044, lon: 11.3952831, season: .yearRound,
              desc: "Moderne Standseilbahn (Zaha Hadid) von der Innsbrucker Altstadt/Congress auf die Hungerburg, mit Halt beim Alpenzoo. Ganzjährig.",
              hours: "ganzjährig, ca. 07:15–19:15", url: "https://nordkette.com/top-of-innsbruck/hungerburgbahn/",
              tickets: ["Innsbruck-Hungerburg-Innsbruck": 14.00, "Einzelfahrt": 8.40]),
            f("Seegrubenbahn (Nordkette)", .bergbahn, "Höhenstraße 145, 6020 Innsbruck",
              lat: 47.2861245, lon: 11.3990108, season: .yearRound,
              desc: "Pendelbahn von der Hungerburg auf die Seegrube (1.905 m). Wandern, Aussicht über Innsbruck, Klettersteig. Ganzjährig.",
              hours: "ganzjährig, ca. 08:30–17:30", notes: "Ausgenommen Bergsilvester.",
              url: "https://nordkette.com/top-of-innsbruck/seegrubenbahn/",
              tickets: ["Innsbruck-Seegrube Hin- u. Retour": 50.40, "Einzelfahrt": 30.20]),
            f("Hafelekarbahn (Nordkette)", .bergbahn, "Höhenstraße 145, 6020 Innsbruck",
              lat: 47.3064888, lon: 11.3796608, season: .yearRound,
              desc: "Top of Innsbruck (2.256 m). Ausgezeichnete Österreichische Sommerbahn, im Winter Freeride. Ganzjährig.",
              hours: "ganzjährig, ca. 09:00–17:00", url: "https://nordkette.com/top-of-innsbruck/hafelekarbahn/",
              tickets: ["Top of Innsbruck Hin- u. Retour": 56.00, "Einzelfahrt": 33.60]),
            f("Patscherkofelbahn Igls", .bergbahn, "Römerstraße 81, 6080 Igls",
              lat: 47.2219085, lon: 11.426081, season: .yearRound,
              hours: "Sommer- & Winterbetrieb, Zeiten siehe Website (ohne Gewähr)",
              url: "https://www.patscherkofelbahn.at/",
              tickets: ["Berg und Talfahrt Sommer": 33.00, "Einzelfahrt Sommer": 22.30]),
            f("Muttereralm Bergbahnen", .bergbahn, "Nockhofweg 40, 6162 Mutters",
              lat: 47.222546, lon: 11.366281, season: .yearRound,
              hours: "Sommer- & Winterbetrieb, Zeiten siehe Website (ohne Gewähr)",
              notes: "Freizeitticket-Partner (kostenloses Parken für FTT-Inhaber).",
              url: "https://www.muttereralm.at",
              tickets: ["Berg und Talfahrt Sommer": 28.00, "Einzelfahrt Sommer": 23.00,
                        "Einzelfahrt Bike mit FTT": 9.00, "Tageskarte Bike mit FTT": 27.00,
                        "Tagesticket Ski (Winter)": 39.00]),
            f("Glungezerbahn Tulfes", .bergbahn, "Glungezerstraße 14, 6075 Tulfes",
              lat: 47.2563435, lon: 11.5354142, season: .yearRound,
              hours: "Sommer- & Winterbetrieb, Zeiten siehe Website (ohne Gewähr)",
              notes: "Die Glungezerbahn fährt in 2 Sektionen bis zur Bergstation Tulfein. Sektion 1 = Talstation zur Mittelstation Halsmarter; Sektion 2 = Mittelstation Halsmarter zur Bergstation Tulfein; Für eine Berg- und Talfahrt bis zur Mittelstation Halsmarter benötigt man 2 Fahrten. Für eine Berg- und Talfahrt bis zur Tulfein Alm benötigt man 4 Fahrten.",
              url: "https://www.glungezerbahn.at",
              tickets: ["1 Fahrt Sommer": 14.50, "2 Fahrten Sommer": 20.50,
                        "3 Fahrten Sommer": 25.00, "4 Fahrten Sommer": 31.00,
                        "Tagesticket Ski (Winter)": 38.00]),
            f("Axamer Lizum", .bergbahn, "Axamer Lizum 6, 6094 Axams",
              lat: 47.1953914, lon: 11.3020575, season: .yearRound,
              hours: "Sommer- & Winterbetrieb, Zeiten siehe Website (ohne Gewähr)",
              notes: "Freizeitticket Tirol gültig. Sommerbetrieb (Hoadlbahn) nur im Hochsommer.",
              url: "https://www.axamer-lizum.at",
              tickets: ["Berg und Talfahrt Sommer": 29.00, "Einzelfahrt Sommer": 21.50,
                        "Tagesticket Ski (Winter)": 65.00]),
            f("Rangger Köpfl Oberperfuss", .bergbahn, "Peter-Anich-Weg 11, 6173 Oberperfuss",
              lat: 47.2455463, lon: 11.2374476, season: .yearRound,
              hours: "Sommer- & Winterbetrieb, Zeiten siehe Website (ohne Gewähr)",
              url: "https://www.rangger-koepfl.at",
              tickets: ["1 Fahrtenkarte Sommer": 15.00, "2 Fahrtenkarte Sommer": 21.00,
                        "3 Fahrtenkarte Sommer": 26.00, "4 Fahrtenkarte Sommer": 30.00,
                        "5 Fahrtenkarte Sommer": 34.00, "6 Fahrtenkarte Sommer": 36.00,
                        "Tagesticket Ski (Winter)": 47.00]),
            f("Stubaier Gletscher", .bergbahn, "Mutterberg 2, 6167 Neustift im Stubaital",
              lat: 47.0107299, lon: 11.1550099, season: .yearRound,
              desc: "Größtes Gletscherskigebiet Österreichs. Schneesicher, Gletscherbahnen bis 3.210 m, Aussichtsplattform Top of Tyrol. Sommerbetrieb ab Ende Juni. Ticketpreise variieren - Ticketshop auf Webseite überprüfen.",
              hours: "saisonal", url: "https://www.stubaier-gletscher.com",
              tickets: ["TOP OF TYROL Ticket, 3.165 m (6 Sektionen)": 40.70,
                        "1 Sektion - Bergfahrt Mittelstation Fernau, 2.300 m": 10.70,
                        "2 Sektionen - Berg-/Talfahrt Fernau od. Bergfahrt Eisgrat": 21.00,
                        "3 Sektionen - Bergfahrt Schaufeljoch / TOP OF TYROL": 27.40,
                        "4 Sektionen - Berg-/Talfahrt Eisgrat, 2.900 m": 32.90,
                        "5 Sektionen - Bergfahrt Schaufeljoch + 2 Teilstrecken Talfahrt": 38.20,
                        "Tagesticket Ski (Winter)": 64.00]),
            f("Schlick 2000 Fulpmes", .bergbahn, "Tschaffinis Umgebung 26, 6166 Fulpmes",
              lat: 47.1553223, lon: 11.3434687, season: .yearRound,
              hours: "Sommer- & Winterbetrieb, Zeiten siehe Website (ohne Gewähr)",
              url: "https://www.stubai.at/skigebiete/schlick2000/",
              tickets: ["Berg- oder Talfahrt (Tal - Bergstation Kreuzjoch)": 25.20,
                        "Berg- und Talfahrt (Tal - Bergstation Kreuzjoch)": 35.50,
                        "Berg- oder Talfahrt (Tal - Bergstation Galtberg)": 25.20,
                        "Berg- oder Talfahrt (Tal - Froneben)": 16.70,
                        "Berg- und Talfahrt (Tal - Froneben)": 23.00,
                        "Bergfahrt (Froneben - Bergstation Galtberg)": 19.80,
                        "1-Tages-Wanderkarte (alle Bahnen 1x hin/retour)": 35.50,
                        "Tagesticket Ski (Winter)": 55.00]),
            f("Serlesbahnen Mieders", .bergbahn, "Waldrasterweg 1, 6142 Mieders",
              lat: 47.1636343, lon: 11.380008, season: .yearRound,
              hours: "Sommer- & Winterbetrieb, Zeiten siehe Website (ohne Gewähr)",
              notes: "Beste Österreichische Sommer-Bergbahn. Sommerticket berechtigt am Kauftag zum Miederer Schwimmbad.",
              url: "https://www.stubai.at/skigebiete/serlesbahnen/",
              tickets: ["Bergfahrt und Talfahrt": 23.50, "Bergfahrt": 15.50,
                        "Talfahrt": 15.50, "Tagesticket Ski (Winter)": 44.00]),
            f("Elferbahnen Neustift", .bergbahn, "Moos 12, 6167 Neustift im Stubaital",
              lat: 47.1115952, lon: 11.3122902, season: .yearRound,
              hours: "Sommer- & Winterbetrieb, Zeiten siehe Website (ohne Gewähr)",
              notes: "Freizeitticket-Vorteilspartner. Sommer: Wandern, Biken, Paragleiten, größte begehbare Sonnenuhr.",
              url: "https://www.stubai.at/skigebiete/elferbahnen/",
              tickets: ["Bergfahrt und Talfahrt": 22.00, "Bergfahrt": 16.00,
                        "Tagesticket Ski (Winter)": 48.50]),
            f("Ski- & Freizeit-Arena Bergeralm", .bergbahn, "Huebenweg 25, 6150 Steinach am Brenner",
              lat: 47.0869418, lon: 11.4597823, season: .yearRound,
              hours: "Sommer- & Winterbetrieb, Zeiten siehe Website (ohne Gewähr)",
              notes: "Sommer: Bikepark Tirol, Wasser- und Erlebniswelt Bärenbachl.",
              url: "https://www.bergeralm.net",
              tickets: ["Tal – Mitte": 14.20, "Tal – Mitte + Retour": 21.90,
                        "Tal – Berg": 28.20, "Tal – Berg + Retour": 41.90,
                        "Tagesticket Ski (Winter)": 52.00]),
            f("Bergbahnen Rosshütte Seefeld", .bergbahn, "Talstation 419, 6100 Seefeld",
              lat: 47.3319211, lon: 11.199789, season: .yearRound,
              hours: "Sommer- & Winterbetrieb, Zeiten siehe Website (ohne Gewähr)",
              notes: "Freizeitticket Tirol gültig. Sommer: 3 Bahnen + Erlebnisspielplatz.",
              url: "https://www.rosshuette.at",
              tickets: ["Topkarte Sommer (alle 3 Bahnen)": 38.00, "Tagesticket Ski (Winter)": 59.50]),
            f("Kellerjochbahn Schwaz", .bergbahn, "Pillbergstraße 210, 6136 Pill",
              lat: 47.3208864, lon: 11.7197529, season: .yearRound,
              hours: "Sommer- & Winterbetrieb, Zeiten siehe Website (ohne Gewähr)",
              notes: "Mitglied Freizeitticket Tirol. Sommer: Wandern, längste Naturrodelbahn Nordtirols, Abenteuerspielplatz.",
              url: "https://www.kellerjochbahn.at",
              tickets: ["Bergfahrt oder Talfahrt": 20.00, "Bergfahrt und Talfahrt": 16.00,
                        "Tagesticket Ski (Winter)": 42.00]),
            f("Bergbahnen Kühtai", .bergbahn, "Kühtai 48, 6183 Kühtai",
              lat: 47.214308, lon: 11.0260581, season: .yearRound,
              hours: "Sommer- & Winterbetrieb, Zeiten siehe Website (ohne Gewähr)",
              notes: "Sommer: DreiSeenBahn (bis Mitte September) auf 2.410 m, Bergseen, Klettersteige, Knappenweg. (Kuppelbare 4er-Sesselbahn mit Wetterschutzhauben)",
              url: "https://www.kuehtai.info",
              tickets: ["DreiSeenBahn Berg- & Talfahrt Sommer": 25.00,
                        "DreiSeenBahn Bergfahrt Sommer": 20.00,
                        "DreiSeenBahn Talfahrt Sommer": 17.50,
                        "Tagesticket Ski (Winter)": 55.00]),
            f("Bergbahnen Hochkössen", .bergbahn, "Thurnbichl 47, 6345 Kössen",
              lat: 47.6532577, lon: 12.4209928, season: .yearRound,
              hours: "Sommer- & Winterbetrieb, Zeiten siehe Website (ohne Gewähr)",
              notes: "Sommer: Wandern, Biken, Paragleiten am Unterberghorn.",
              url: "https://skisport.com/hochkoessen/de",
              tickets: ["Tagesticket Sommer": 40.00, "Tagesticket Ski (Winter)": 39.00]),
            f("Skiregion Gurgl", .bergbahn, "Gurglerstraße 93, 6456 Obergurgl",
              lat: 46.8756855, lon: 11.0332784, season: .yearRound,
              hours: "Sommer- & Winterbetrieb, Zeiten siehe Website (ohne Gewähr)",
              notes: "Sommerbetrieb nur eingeschränkt (Kirchenkarbahn, Hohe Mut Bahn) im Hochsommer.",
              url: "https://www.gurgl.com",
              tickets: ["Berg- und Talfahrt Sommer": 28.00, "Tagesticket Ski (Winter)": 64.00]),
            f("Bergbahnen Kappl", .bergbahn, "Paznauntalstraße 483, 6555 Kappl",
              lat: 47.0603857, lon: 10.3742012, season: .yearRound,
              hours: "Sommer- & Winterbetrieb, Zeiten siehe Website (ohne Gewähr)",
              notes: "Freizeitticket Tirol gültig. Sommer: Diasbahn, Sunny Mountain Erlebnispark, MTB-Trails.",
              url: "https://www.kappl.com",
              tickets: ["Bergfahrt Diasbahn": 17.50, "Talfahrt Diasbahn": 11.00,
                        "Bergfahrt und Talfahrt Diasbahn": 23.00,
                        "FTT Bike-Transport einfach Diasbahn": 13.50,
                        "Bergfahrt und Talfahrt Alblittbahn": 13.50,
                        "Kombiticket Sommer (Dias + Alblitt)": 29.00,
                        "Tagesticket Ski (Winter)": 67.00]),
            f("Bergbahnen Silvretta Galtür", .bergbahn, "Wirl 39, 6563 Galtür",
              lat: 46.9662609, lon: 10.1621497, season: .yearRound,
              hours: "Sommer- & Winterbetrieb, Zeiten siehe Website (ohne Gewähr)",
              notes: "Freizeitticket Tirol gültig. Sommer: Alpkogelbahn zu Bikepark, Boulderpark, Klettersteig.",
              url: "https://www.galtuer.com",
              tickets: ["Alpkogelbahn Berg- & Talfahrt Sommer": 21.00, "Tagesticket Ski (Winter)": 55.00]),
            f("Silvrettaseilbahn Ischgl", .bergbahn, "Silvrettaplatz 2, 6561 Ischgl",
              lat: 47.0099059, lon: 10.2880859, season: .yearRound,
              hours: "Sommer- & Winterbetrieb, Zeiten siehe Website (ohne Gewähr)",
              notes: "Freizeitticket Tirol gültig. Silvretta Arena 239 km. Sommer: 6 Bahnen, Erlebnispark Vider Truja.",
              url: "https://www.ischgl.com",
              tickets: ["Tagesticket - Schmugglerticket": 48.00,
                        "Ischgl - Viderjoch - Berg- und Talfahrt": 32.00,
                        "Ischgl - Idalp - Berg- und Talfahrt": 27.00,
                        "Idalp - Viderjoch - Berg- und Talfahrt": 16.00,
                        "Tagesticket Ski (Winter)": 79.00]),
            f("Ski Arlberg (St. Anton)", .bergbahn, "Kandaharweg 9, 6580 St. Anton am Arlberg",
              lat: 47.128157, lon: 10.2628603, maxEntries: 3, season: .yearRound,
              hours: "Sommer- & Winterbetrieb, Zeiten siehe Website (ohne Gewähr)",
              notes: "Größtes zusammenhängendes Skigebiet Österreichs. Sommer: 5 Bahnen, Arlberg Trail, Klettersteig. Das Freizeitticket gilt für 3 Zutritte. Falls während der Wintersaison die drei Zutritte nicht eingelöst werden, ist dies auch während des Sommerbetriebs möglich. Das Freizeitticket gilt im Sommer nur in St. Anton!",
              url: "https://www.skiarlberg.at",
              tickets: ["Tagesticket Sommer": 39.00, "Tagesticket Ski (Winter)": 75.00]),
            f("Skilift Geigenbühel Seefeld", .bergbahn, "Geigenbühelstraße 505, 6100 Seefeld",
              lat: 47.3340398, lon: 11.1862739, season: .winter,
              hours: "Wintersaison (ohne Gewähr)",
              notes: "Kleiner Anfänger-/Kinderlift im Zentrum (Happy Ski Card). Kein Sommerbetrieb.",
              url: "https://www.geigenbuehel.at", tickets: ["Tageskarte": 20.00]),
            f("Birkenlift Seefeld", .bergbahn, "Leutascherstraße 634, 6100 Seefeld",
              lat: 47.3369186, lon: 11.1788537, season: .winter,
              hours: "Wintersaison (ohne Gewähr)",
              notes: "Kleiner Anfänger-/Kinderlift (Happy Ski Card). Kein Sommerbetrieb.",
              url: "https://www.birkenlift.at",
              tickets: ["Vormittag 09:00 - 13:00 Uhr": 29.00, "Tageskarte ab 09:00": 38.00,
                        "Tageskarte ab 11:00": 34.00, "Tageskarte ab 13:00": 29.00,
                        "Tageskarte ab 14:00": 27.00]),
            f("Bergbahn Leutasch Katzenkopf", .bergbahn, "Weidach 381a, 6105 Leutasch",
              lat: 47.363992, lon: 11.165633, season: .yearRound,
              hours: "Sommer- & Winterbetrieb, Zeiten siehe Website (ohne Gewähr)",
              notes: "Im Sommer ist der 3-er Sessellift und das Förderband geöffnet.",
              url: "https://www.katzenkopf-leutasch.at",
              tickets: ["Berg und Talfahrt Sessellift": 17.00, "Tageskarte Bikepark mit FTT": 21.00]),
            f("Hüttegglift Weerberg", .bergbahn, "Zallerstraße 81, 6133 Weerberg",
              lat: 47.2908832, lon: 11.6751165, season: .winter,
              hours: "Wintersaison (ohne Gewähr)", url: "https://www.huettegglift.at/",
              tickets: ["Tageskarte 9:00 bis 16:00 Uhr": 20.00]),
            f("Schilift Kinderland Rinn", .bergbahn, "Hauptstraße 2c, 6074 Rinn",
              lat: 47.2475759, lon: 11.4969956, season: .winter,
              hours: "Wintersaison (ohne Gewähr)", url: "https://www.archenstadl-lift.tirol/",
              tickets: ["Tageskarte": 16.00]),
            f("Schwannerlift Weerberg", .bergbahn, "Mitterberg 59, 6133 Weerberg",
              lat: 47.3018579, lon: 11.6750377, season: .winter,
              hours: "Wintersaison (ohne Gewähr)",
              url: "https://www.tirol.at/aktivitaeten/sport/skifahren/skigebiete/skigebiete-schwannerlifte-weerberg",
              tickets: ["Tageskarte": 18.00]),
            f("Skigebiet Kolsassberg", .bergbahn, "Rettenbergstraße 25, 6115 Kolsassberg",
              lat: 47.2912633, lon: 11.6466064, season: .winter,
              hours: "Wintersaison (ohne Gewähr)", url: "https://www.kolsassberglift.at/",
              tickets: ["Tageskarte": 14.00]),
            f("Skilift Trins", .bergbahn, "Trins 36, 6152 Trins",
              lat: 47.0774016, lon: 11.4134425, season: .winter,
              hours: "Wintersaison (ohne Gewähr)", url: "https://www.schilift-trins.at/",
              tickets: ["Tageskarte": 20.50]),
            f("Burglift Stans", .bergbahn, "Vogelsang 213a, 6135 Stans",
              lat: 47.3690523, lon: 11.7141616, season: .winter,
              hours: "Wintersaison (ohne Gewähr)", url: "http://www.burglift.at/",
              tickets: ["Tageskarte": 30.00]),
            f("Sonnberglift Gries im Sellrain", .bergbahn, "Gries 17, 6182 Gries im Sellrain",
              lat: 47.1949452, lon: 11.1603344, season: .winter,
              hours: "Wintersaison (ohne Gewähr)", url: "https://www.sonnenberglift.at/de",
              tickets: ["Tageskarte": 19.50]),
            f("Sonnenberglift Milders", .bergbahn, "Franz-Senn-Straße 92, 6167 Neustift",
              lat: 47.0986635, lon: 11.2803794, season: .winter,
              hours: "Wintersaison (ohne Gewähr)",
              url: "https://www.stubai.at/skigebiete/uebungslifte-im-tal/",
              tickets: ["Tageskarte": 16.00]),
            f("Vögelsberg Wattens", .bergbahn, "Vögelsberg 4, 6112 Wattens",
              lat: 47.2758554, lon: 11.5925358, season: .winter,
              hours: "Wintersaison (ohne Gewähr)", url: "http://voegelsberg.at/",
              tickets: ["Tageskarte": 19.50]),
            f("Wildstättlift Wattenberg", .bergbahn, "Wattenberg 23a, 6113 Wattenberg",
              lat: 47.2748091, lon: 11.6128271, season: .winter,
              hours: "Wintersaison (ohne Gewähr)", url: "https://www.wildstaettlift.at/",
              tickets: ["Tageskarte": 18.00]),

            // ===== EISLAUFEN =====
            f("Eislaufplatz Wattens", .eislaufen, "Sebastian-Schrott-Straße 7, 6112 Wattens",
              lat: 47.2960893, lon: 11.5822202, season: .winter,
              hours: "Wintersaison (ohne Gewähr)",
              url: "https://www.wattens.com/sport-freizeit/#eislaufplatz",
              tickets: ["Tageskarte": 4.80]),
            f("Eislaufplatz Hötting West", .eislaufen, "Franz-Baumann-Weg 8, 6020 Innsbruck",
              lat: 47.2662543, lon: 11.3430472, season: .winter,
              hours: "Wintersaison (ohne Gewähr)", url: "https://www.ikb.at",
              tickets: ["Tageskarte": 5.50, "Schlittschuhverleih": 4.50]),
            f("Eislaufplatz Sillpark", .eislaufen, "Museumstraße 38, 6020 Innsbruck",
              lat: 47.2660527, lon: 11.4040991, season: .winter,
              hours: "Wintersaison (ohne Gewähr)", tickets: ["Tageskarte": 4.00]),
            f("Eislaufplatz Igls", .eislaufen, "Zimmerwiese, 6080 Innsbruck",
              lat: 47.2289642, lon: 11.4140006, season: .winter,
              hours: "Wintersaison (ohne Gewähr)", tickets: ["Tageskarte": 4.50]),
            f("Eislaufplatz Baggersee", .eislaufen, "Archenweg 62, 6020 Innsbruck",
              lat: 47.2664023, lon: 11.4492881, season: .winter,
              hours: "Wintersaison (ohne Gewähr)", tickets: ["Tageskarte": 5.00]),
            f("Olympiaworld – Tiroler Wasserkraftarena", .eislaufen, "Olympiastraße 10, 6020 Innsbruck",
              lat: 47.2582557, lon: 11.4097944, season: .winter,
              hours: "Eishallen ganzjährig, Zeiten siehe Website (ohne Gewähr).",
              notes: "Leihschlittschuhe sind ausreichend vorhanden. Die Verleihgebühr beträgt € 6,50",
              url: "https://www.olympiaworld.at/angebote/publikums-und-schuleislauf/",
              tickets: ["Tageskarte": 8.00]),
            f("Eishalle Götzens", .eislaufen, "Neu-Götzner-Straße 48, 6091 Götzens",
              lat: 47.2328198, lon: 11.3223796, season: .winter,
              hours: "Wintersaison (ohne Gewähr)", url: "https://www.goetzens.gv.at/Eissportzentrum",
              tickets: ["Tageskarte": 6.00]),
            f("Eislaufplatz Schwaz", .eislaufen, "Johannes Messner Weg 12, 6130 Schwaz",
              lat: 47.352654, lon: 11.7157405, season: .winter,
              hours: "Wintersaison (ohne Gewähr)",
              url: "https://www.schwaz.at/stadtleben/sport/sportanlagen-u-infrastruktur/eislaufplatz/",
              tickets: ["Tageskarte": 5.00]),
            f("Eislaufplatz Silz", .eislaufen, "Raimund-Wallnöfer-Weg 8, 6424 Silz",
              lat: 47.2630424, lon: 10.9300076, season: .winter,
              hours: "Wintersaison (ohne Gewähr)",
              url: "https://www.silz.gv.at/Einrichtungen/Freizeit_und_Soziales/Eis_Arena",
              tickets: ["Tageskarte": 4.50]),
            f("Eishalle Steinach", .eislaufen, "Kranebitten, 6150 Steinach am Brenner",
              lat: 47.0969359, lon: 11.4677615, season: .winter,
              hours: "Wintersaison (ohne Gewähr)",
              url: "https://www.steinach.gv.at/Einrichtungen/Infrastruktur/Kunsteis-_und_Mehrzweckhalle",
              tickets: ["Tageskarte": 4.60]),
            f("Eislaufplatz Trins", .eislaufen, "Trins 36, 6152 Trins",
              lat: 47.0774016, lon: 11.4134425, season: .winter,
              hours: "Wintersaison (ohne Gewähr)", url: "https://www.schilift-trins.at/",
              tickets: ["Tageskarte": 4.00]),
            f("Eislaufplatz Vomp", .eislaufen, "Dorf 69, 6134 Vomp",
              lat: 47.3447185, lon: 11.6913819, season: .winter,
              hours: "Wintersaison (ohne Gewähr)", url: "https://www.vomp.gv.at/Kunsteisbahn",
              tickets: ["Tageskarte": 3.00]),
            f("Eislaufplatz Zirl", .eislaufen, "Bühelstraße 1, 6170 Zirl",
              lat: 47.2666237, lon: 11.2338788, season: .winter,
              hours: "Wintersaison (ohne Gewähr)", url: "https://www.zirl.gv.at/Eislaufplatz",
              tickets: ["Tageskarte": 4.50]),

            // ===== SCHWIMMBÄDER =====
            f("Hallenbad Amraserstraße", .schwimmbad, "Amraser Straße 3, 6020 Innsbruck",
              lat: 47.265, lon: 11.4054, perDay: true, season: .yearRound,
              occupancy: "https://www.ikb.at/baeder/auslastung",
              hours: "Ganzjährig, Zeiten siehe Website (ohne Gewähr)",
              notes: "Laut AGB ganztägig; max. 1 IKB-Bad pro Tag.",
              url: "https://www.ikb.at/baeder", tickets: ["4-Stunden-Karte": 9.50]),
            f("Hallenbad Höttinger Au", .schwimmbad, "Fürstenweg 12, 6020 Innsbruck",
              lat: 47.2650833, lon: 11.3810968, timeMin: 150, perDay: true, season: .yearRound,
              occupancy: "https://www.ikb.at/baeder/auslastung",
              desc: "Sportbad mit Wettkampfbecken (permanente Bahnenabtrennung), Lehrschwimmbecken. Ideal für Bahnenschwimmer.",
              hours: "Ganzjährig, tägl. wechselnd (siehe IKB) - Sommersperre von 4.7. bis 6.9.2026",
              notes: "Laut AGB 2,5 Std. pro Besuch; max. 1 IKB-Bad pro Tag.",
              url: "https://www.ikb.at/baeder",
              tickets: ["4-Stunden-Karte": 9.50, "2,5-Stunden-Sporttarif": 7.50]),
            f("Hallenbad Olympisches Dorf", .schwimmbad, "Kugelfangweg 46, 6020 Innsbruck",
              lat: 47.2693948, lon: 11.4470431, timeMin: 240, perDay: true, season: .yearRound,
              occupancy: "https://www.ikb.at/baeder/auslastung",
              desc: "Familienbad mit 2 Riesenrutschen (107 m & 61 m), Babybecken, ganzjährigem Freibecken, Palmengarten. 30–32 °C.",
              hours: "Ganzjährig, tägl. wechselnd (siehe IKB) - Sommersperre von 10.8. bis 11.9.2026",
              notes: "Laut AGB 4 Std. pro Besuch; max. 1 IKB-Bad pro Tag.",
              url: "https://www.ikb.at/baeder",
              tickets: ["4-Stunden-Karte": 12.80, "Abendkarte": 10.20]),
            f("Telfer Bad", .schwimmbad, "Weißenbachgasse 17, 6410 Telfs",
              lat: 47.3049865, lon: 11.0686682, maxEntries: 3, season: .yearRound,
              occupancy: "https://www.telferbad.at",
              hours: "Hallenbad ganzjährig, Freibad im Sommer (siehe Website)",
              notes: "Laut FTT-AGB 3 Zutritte pro Saison. Aufpreis Sauna 20€ pro Tag",
              url: "https://www.telferbad.at",
              tickets: ["4-Stunden-Karte": 11.00, "Tageskarte": 14.50, "2-Stunden-Tarif": 8.50]),
            f("Badesee Weißlahn Terfens", .schwimmbad, "Weißlahn 4, 6123 Terfens",
              lat: 47.3221296, lon: 11.6569908, season: .summer,
              hours: "Badesaison im Sommer (ohne Gewähr)",
              url: "https://www.hall-wattens.at/de/badesee-weisslahn.html",
              tickets: ["Tageskarte": 5.50]),
            f("Natterer See", .schwimmbad, "Natterer See 1, 6161 Natters",
              lat: 47.2374942, lon: 11.3412973, season: .summer,
              hours: "Badesaison im Sommer (ohne Gewähr)",
              url: "https://www.natterersee.com/badesee/wasserspass",
              tickets: ["Tageskarte": 8.00]),
            f("Freischwimmbad Völser Badl", .schwimmbad, "Blaike 7, 6176 Völs",
              lat: 47.2525747, lon: 11.3254314, season: .summer,
              hours: "Sommersaison (ca. Mai–Sept), siehe Website (ohne Gewähr)",
              url: "https://www.voels.at/Freischwimmbad_Voelser_Badl_",
              tickets: ["Tageskarte": 6.50]),
            f("Freibad Wattens", .schwimmbad, "Dr.-Karl-Stainer-Straße 32, 6112 Wattens",
              lat: 47.29473, lon: 11.58058, season: .summer,
              hours: "Sommersaison (ca. Mai–Sept), siehe Website (ohne Gewähr)",
              url: "https://www.hall-wattens.at/de/schwimmen-alpenschwimmbad.html",
              tickets: ["Tageskarte ohne Bürgerkarte": 10.90, "Tageskarte mit Bürgerkarte": 7.50]),
            f("Baggersee Rossau", .schwimmbad, "Josef-Mayr-Nusser-Weg 29, 6020 Innsbruck",
              lat: 47.2655522, lon: 11.4472878, season: .summer,
              occupancy: "https://www.ikb.at/baeder/auslastung",
              hours: "Badesaison im Sommer (ohne Gewähr)", url: "https://www.ikb.at/baeder",
              tickets: ["Tageskarte": 5.90, "Halbtageskarte ab 14 Uhr": 4.30]),
            f("Tivoli Freibad", .schwimmbad, "Purtschellerstraße 1, 6020 Innsbruck",
              lat: 47.260231, lon: 11.4081709, season: .summer,
              occupancy: "https://www.ikb.at/baeder/auslastung",
              hours: "Sommersaison (ca. Mai–Sept), siehe IKB (ohne Gewähr)",
              url: "https://www.ikb.at/baeder",
              tickets: ["Tageskarte": 6.60, "Halbtageskarte ab 14 Uhr": 4.70,
                        "Spätkarte ab 16 Uhr": 2.70]),
            f("Schwimmbad Hall", .schwimmbad, "Scheidensteinstraße 24, 6060 Hall in Tirol",
              lat: 47.2846783, lon: 11.4961004, season: .summer,
              hours: "Sommersaison (ca. Mai–Sept), siehe Website (ohne Gewähr)",
              url: "https://www.hall.ag/Freizeit/Schwimmbad-Hall",
              tickets: ["Tageskarte": 8.00, "2h-Ticket": 5.70, "Spätkarte ab 16 Uhr": 5.00]),
            f("Schwimmbad Inzing", .schwimmbad, "Sportplatzweg 35, 6401 Inzing",
              lat: 47.2751665, lon: 11.1897786, season: .summer,
              hours: "Sommersaison (ca. Mai–Sept), siehe Website (ohne Gewähr)",
              url: "https://www.inzing.gv.at/Unser_Inzing/Schwimmbad",
              tickets: ["Tageskarte": 6.50]),
            f("Schwimmbad Mieders", .schwimmbad, "Dorfstraße 19, 6142 Mieders",
              lat: 47.1666232, lon: 11.3847644, season: .summer,
              hours: "Sommersaison (Juni–Aug), siehe Website (ohne Gewähr)",
              url: "https://www.mieders.net/Unser_Mieders/Freizeit/Miederer_Badl",
              tickets: ["Tageskarte": 7.00, "Halbtageskarte ab 12.00 Uhr": 6.00]),
            f("Schwimmbad Mutters", .schwimmbad, "Birchfeld 39, 6162 Mutters",
              lat: 47.2259146, lon: 11.3681413, season: .summer,
              hours: "Sommersaison (ca. Mai–Sept), siehe Website (ohne Gewähr)",
              url: "https://www.mutters.gv.at/Unser_Mutters/Freizeit/Familienbad_Mutters",
              tickets: ["Tageskarte": 7.00]),
            f("Erlebnisschwimmbad Schwaz", .schwimmbad, "Innsbruckerstraße 72, 6130 Schwaz",
              lat: 47.3373165, lon: 11.7049123, season: .summer,
              occupancy: "https://www.schwaz.at/schwimmbadauslastung/",
              desc: "Erlebnisfreibad mit Rutsche, Sprungbecken und Liegewiese.",
              hours: "Sommersaison, ca. 09:00–19:00 (ohne Gewähr)",
              url: "https://www.schwaz.at/news/aktuelles/newsdetail/familien-und-erlebnisschwimmbad-schwaz/",
              tickets: ["Tageskarte": 5.70]),
            f("Strandperle Seefeld", .schwimmbad, "Innsbrucker Straße 500, 6100 Seefeld",
              lat: 47.3225485, lon: 11.1923124, season: .summer,
              hours: "Badesaison im Sommer (siehe Webseite)",
              url: "https://www.restaurant-seefeld.at/sommerwelt",
              tickets: ["Tageskarte": 8.40, "Ab 16:00": 5.00]),
            f("Freischwimmbad Steinach", .schwimmbad, "Kranebitten 199, 6150 Steinach am Brenner",
              lat: 47.0960439, lon: 11.4682022, season: .summer,
              hours: "Sommersaison (ca. Mai–Sept), siehe Website (ohne Gewähr)",
              url: "https://www.steinach.gv.at/Einrichtungen/Infrastruktur/Schwimmbad",
              tickets: ["Tageskarte": 5.50]),
            f("Badeanlage Zirl", .schwimmbad, "Schwimmbadweg 12, 6170 Zirl",
              lat: 47.2766746, lon: 11.2366127, season: .summer,
              hours: "Sommersaison (ca. Mai–Sept), siehe Website (ohne Gewähr)",
              url: "https://www.zirl.gv.at/Einrichtungen/Kultur_und_Sport/Schwimmbad",
              tickets: ["Tageskarte": 5.20]),

            // ===== KUNST & KULTUR (Museen) =====
            f("Museum Wattens", .museum, "Innsbrucker Straße 2, 6112 Wattens",
              lat: 47.2913427, lon: 11.5926848, season: .yearRound,
              hours: "Zeiten siehe Website (ohne Gewähr)", url: "https://www.museum-wattens.com/",
              tickets: ["Eintritt": 6.00]),
            f("Tirol Panorama mit Kaiserjägermuseum", .museum, "Bergisel 1-2, 6020 Innsbruck",
              lat: 47.2504764, lon: 11.4015764, maxEntries: 3, season: .yearRound,
              hours: "Mi – Mo 9 – 17 Uhr - letzter Einlass 16.30 Uhr. Sonderöffnungszeiten siehe Website (ohne Gewähr)",
              notes: "Laut AGB 3 Zutritte pro Saison.", url: "https://www.tiroler-landesmuseen.at",
              tickets: ["Eintritt": 9.00]),
            f("Museum der Völker Schwaz", .museum, "St. Martin 16, 6130 Schwaz",
              lat: 47.3508596, lon: 11.7182851, season: .yearRound,
              hours: "Zeiten siehe Website (ohne Gewähr)", url: "https://www.museumdervoelker.com",
              tickets: ["Eintritt": 9.00]),
            f("Swarovski Kristallwelten", .museum, "Kristallweltenstraße 1, 6112 Wattens",
              lat: 47.29471, lon: 11.60116, maxEntries: 3, season: .yearRound,
              desc: "Kunst-/Erlebniswelt rund um Kristall: Wunderkammern, Riese, Spielturm, Garten.",
              hours: "tägl. 09:00–19:00 (ohne Gewähr)", notes: "Laut AGB 3 Zutritte pro Saison.",
              url: "https://kristallwelten.swarovski.com",
              tickets: ["Tagesticket Erwachsener": 25.00, "Tagesticket Kind": 9.00]),
            f("Audioversum Innsbruck", .museum, "Wilhelm-Greil-Straße 23, 6020 Innsbruck",
              lat: 47.2634691, lon: 11.3967841, maxEntries: 3, season: .yearRound,
              hours: "Di–So, Zeiten siehe Website (ohne Gewähr)",
              notes: "Laut AGB 3 Zutritte pro Saison.", url: "https://www.audioversum.at",
              tickets: ["Eintritt Erwachsener": 14.00, "Eintritt Kinder 7 bis 15 Jahre": 9.00]),
            f("Museum Goldenes Dachl", .museum, "Herzog-Friedrich-Straße 15, 6020 Innsbruck",
              lat: 47.2686574, lon: 11.3932692, season: .yearRound,
              hours: "Zeiten siehe Website (ohne Gewähr)",
              url: "https://www.innsbruck.gv.at/freizeit/kultur/museen-stadtarchiv/museum-goldenes-dachl",
              tickets: ["Eintritt": 6.00]),
            f("Glockenmuseum Grassmayr", .museum, "Leopoldstraße 53, 6020 Innsbruck",
              lat: 47.256286, lon: 11.398137, season: .yearRound,
              hours: "Montag bis Freitag: ganzjährig, Samstags: vom 01.04. bis 31.12.2026; 10:00 bis 16:00 Uhr; Sonn- und Feiertage geschlossen",
              url: "https://www.grassmayr.at",
              tickets: ["Eintritt": 10.00, "Eintritt Kinder 6 bis 14 Jahre": 6.00]),
            f("Stadtarchiv / Stadtmuseum Innsbruck", .museum, "Badgasse 2, 6020 Innsbruck",
              lat: 47.2691033, lon: 11.3927079, season: .yearRound,
              hours: "Mo–Do: 9.00-12.00 und 13.00-17.00 Uhr, Fr: 9.00-13.00 Uhr; Sa, So und Feiertag geschlossen (ohne Gewähr)",
              url: "https://www.innsbruck.gv.at/freizeit/kultur/museen-stadtarchiv/stadtarchiv",
              tickets: ["Eintritt": 4.50]),
            f("Zeughaus Innsbruck", .museum, "Zeughausgasse 1, 6020 Innsbruck",
              lat: 47.2707578, lon: 11.4071156, maxEntries: 3, season: .yearRound,
              hours: "Di – So 9 – 17 Uhr, Sonderöffnungszeiten siehe Website (ohne Gewähr)",
              notes: "Laut AGB 3 Zutritte pro Saison.",
              url: "https://www.tiroler-landesmuseen.at/haeuser/zeughaus-in-innsbruck/",
              tickets: ["Eintritt": 9.00]),
            f("Tiroler Volkskunstmuseum", .museum, "Universitätsstraße 2, 6020 Innsbruck",
              lat: 47.2682981, lon: 11.3958512, maxEntries: 3, season: .yearRound,
              hours: "Das Ferdinandeum ist umbaubedingt bis 2028 geschlossen! (ohne Gewähr)",
              notes: "Laut AGB 3 Zutritte pro Saison.",
              url: "https://www.tiroler-landesmuseen.at/haeuser/ferdinandeum/",
              tickets: ["Eintritt": 9.00]),
            f("Hofkirche Innsbruck", .museum, "Universitätsstraße 2, 6020 Innsbruck",
              lat: 47.2682981, lon: 11.3958512, maxEntries: 3, season: .yearRound,
              hours: "Mo – Sa 9 – 17 Uhr - letzter Einlass 16.30 Uhr, So & Feiertag 12.30 – 17 Uhr - Eingang über Volkskunstmuseum (ohne Gewähr)",
              notes: "Laut AGB 3 Zutritte pro Saison.",
              url: "https://www.tiroler-landesmuseen.at/haeuser/hofkirche/",
              tickets: ["Eintritt": 9.00]),
            f("Münze Hall", .museum, "Burg Hasegg 6, 6060 Hall in Tirol",
              lat: 47.2792639, lon: 11.5071043, maxEntries: 3, season: .yearRound,
              hours: "Sommer (April-Okt.): Di–So 10.00-17.00 Uhr; Winter (Nov.-März): Di–Sa 10.00-17.00 Uhr (ohne Gewähr)",
              notes: "Laut AGB 3 Zutritte pro Saison.", url: "https://www.muenze-hall.at",
              tickets: ["Eintritt inkl. Turm": 13.00, "Eintritt inkl. Turm Kinder von 6 bis 16 Jahren": 9.00]),
            f("Tiroler Abend mit Familie Gundolf", .museum, "Kapuzinergasse 11, 6020 Innsbruck",
              lat: 47.270529, lon: 11.4034763, maxEntries: 3, season: .yearRound,
              hours: "Abendveranstaltung, siehe Website (ohne Gewähr)",
              notes: "Kapuzinergasse 11, Eingang in der Ing.-Etzel-Straße. Laut AGB 3 Zutritte pro Saison. Tiroler Abend mit dem FREIZEITTICKET TIROL online buchen (Eintritt OHNE Getränk)",
              url: "https://www.tiroler-abend.at", tickets: ["Eintritt": 35.00]),
        ]
    }
}
