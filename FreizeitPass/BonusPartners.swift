//
//  BonusPartners.swift
//  FreizeitPass
//

import SwiftUI
import MapKit
import SwiftData
import PhotosUI
import Combine

struct BonusPartner: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let discount: String
    let detail: String
    let category: String
    let code: String?
    let website: String?
    let address: String?
    let lat: Double?
    let lon: Double?
    var maxUses: Int = 0   // 0 = unbegrenzt; >0 = feste Anzahl Gratis-/Rabatt-Nutzungen

    var locations: [BonusLocation]? = nil
    var locationType: String? = nil

    var resolvedLocations: [BonusLocation] {
        guard locationType != "online" else { return [] }
        if let locations {
            var seen = Set<String>()
            return locations.filter { !$0.id.isEmpty && seen.insert($0.id).inserted }
        }
        guard address != nil || lat != nil || lon != nil else { return [] }
        return [BonusLocation(id: "primary", name: name, address: address, lat: lat, lon: lon)]
    }

    var mapLocations: [BonusLocation] { resolvedLocations.filter { $0.coordinate != nil } }
    var coordinate: CLLocationCoordinate2D? { mapLocations.first?.coordinate }
    var hasUnmappedLocations: Bool {
        guard locationType != "online" else { return false }
        return resolvedLocations.isEmpty || resolvedLocations.contains { $0.coordinate == nil }
    }

}

enum BonusData {
    static let version = 30
    static let all: [BonusPartner] = [
        .init(name: "Ice Magic Innsbruck", discount: "20 %", detail: "20 % Ermäßigung auf den regulären Ticketpreis bei ICE MAGIC Innsbruck am Landhausplatz. Gültig von Mitte November 2026 bis Mitte Februar 2027.", category: "Erlebnis", code: nil, website: "https://www.freizeitticket.at/bonus/erlebnisse/", address: "Landhausplatz, 6020 Innsbruck", lat: 47.2631, lon: 11.397, locationType: "physical"),
        .init(name: "Airparc Stubai & Zillertal", discount: "10 %", detail: "10 % Ermäßigung auf Tageskarten (DI–FR) im Airparc Stubai & Zillertal sowie € 4,- Ermäßigung auf den Erstbesuch. Keine Doppelrabattierung.", category: "Erlebnis", code: nil, website: "https://airparc.com", address: "AIRPARC Stubai: Telfer Landesstraße 1, 6165 Telfes im Stubai; AIRPARC Zillertal: Gewerbestraße 6, 6272 Kaltenbach", lat: 47.160662, lon: 11.3551086, locations: [BonusLocation(id: "stubai", name: "AIRPARC Stubai", address: "Telfer Landesstraße 1, 6165 Telfes im Stubai", lat: 47.160662, lon: 11.3551086), BonusLocation(id: "zillertal", name: "AIRPARC Zillertal", address: "Gewerbestraße 6, 6272 Kaltenbach", lat: 47.2896627, lon: 11.8754628)], locationType: "physical"),
        .init(name: "Corthea Innsbruck", discount: "10 %", detail: "10 % auf alle Anwendungen, online mit Code oder vor Ort bei Vorlage des Tickets. Keine Doppelrabattierung.", category: "Wellness", code: "FREIZEIT10", website: "https://www.corthea.com", address: "Erlerstraße 4, 6020 Innsbruck", lat: 47.2667, lon: 11.3957, locationType: "physical"),
        .init(name: "RAIDERS TIROL - FOOTBALL", discount: "25 %", detail: "25 % Rabatt auf Tickets bei EFA-Heimspielen in der Saison 2026 an der Tages- oder Abendkassa gegen Vorlage des Freizeittickets.", category: "Sport", code: nil, website: "https://www.raiders.at", address: "Stadionstraße 1 (Tivoli Stadion), 6020 Innsbruck", lat: 47.2558, lon: 11.4108, locationType: "physical"),
        .init(name: "Padelfield Tirol", discount: "20 %", detail: "20 % auf Online-Platzbuchungen auf padel-field.at mit Code.", category: "Sport", code: "Freizeit25", website: "https://www.padel-field.at", address: "Valiergasse 15, 6020 Innsbruck", lat: 47.2631, lon: 11.4253, locationType: "physical"),
        .init(name: "192m-Bungy Europabrücke", discount: "bis € 60,-", detail: "Bis € 60,- Ermäßigung beim Online-Kauf eines Jumps (€ 169 statt € 239 vor Ort). Produkt: 192m-Bungy Europabrücke.", category: "Erlebnis", code: "192m-eb-freizeit", website: "https://www.europabruecke.at", address: "Europabrücke, 6141 Schönberg im Stubaital", lat: 47.2089, lon: 11.4019, locationType: "physical"),
        .init(name: "Experience Tirol", discount: "10 %", detail: "10 % auf reguläre Eintrittspreise an der Kassa. Nicht mit anderen Rabatten kombinierbar.", category: "Erlebnis", code: nil, website: "https://www.experiencetirol.com", address: "Maria-Theresien-Straße 31 (Kaufhaus Tyrol), 6020 Innsbruck", lat: 47.2655, lon: 11.3941, locationType: "physical"),
        .init(name: "Your Dome", discount: "€ 2,-", detail: "€ 2,- Ermäßigung auf den regulären Ticketpreis für Erwachsene und Kinder.", category: "Erlebnis", code: nil, website: "https://www.yourdome.tirol", address: "Alte Landstraße 15, 6130 Schwaz", lat: 47.3482, lon: 11.7145, locationType: "physical"),
        .init(name: "WSG Tirol", discount: "3× / Jahr", detail: "3 Eintritte pro Jahr zu Bundesliga-Heimspielen im Tivoli Stadion (eigene FTT-Kassa Ostseite).", category: "Sport", code: nil, website: "https://www.wsg-fussball.at", address: "Stadionstraße 1 (Tivoli Stadion), 6020 Innsbruck", lat: 47.2558, lon: 11.4108, maxUses: 3, locationType: "physical"),
        .init(name: "Kaunertaler Gletscher", discount: "Skipass ab € 17", detail: "Skipass € 29 (Erw.), € 25 (Jug.), € 17 (Kind) mit Freizeitticket.", category: "Erlebnis", code: nil, website: "https://www.kaunertaler-gletscher.at", address: "Gletscherstraße, 6524 Feichten im Kaunertal", lat: 46.8669, lon: 10.733, locationType: "physical"),
        .init(name: "Pitztaler Gletscher", discount: "Skipass ab € 17", detail: "Skipass € 29 (Erw.), € 25 (Jug.), € 17 (Kind) mit Freizeitticket.", category: "Erlebnis", code: nil, website: "https://www.pitztaler-gletscher.at", address: "Mittelberg, 6481 St. Leonhard im Pitztal", lat: 46.9286, lon: 10.8728, locationType: "physical"),
        .init(name: "Holiday on Ice 2027", discount: "15 %", detail: "-15 % für \"Cinema of Dreams\" in oeticket-VVK und an der Abendkassa.", category: "Kultur", code: nil, website: "https://www.holidayonice.com", address: "Olympiastraße 10 (Olympiahalle), 6020 Innsbruck", lat: 47.258, lon: 11.409, locationType: "physical"),
        .init(name: "Invibe", discount: "+2 Monate gratis", detail: "+2 Monate gratis zu jeder neuen Jahresmitgliedschaft. Ein Abo für ganz Tirol.", category: "Sport", code: nil, website: "https://www.invibe.at", address: "INVIBE Axams: Innsbrucker Straße 80, 6094 Axams; INVIBE Brixlegg: Niederfeldweg 9c, 6230 Brixlegg; INVIBE Fiss: Fisser Straße 42/1, 6533 Fiss; INVIBE Fügen: Zillertalstraße 31, 6263 Fügen; INVIBE Hall in Tirol: Behaimstraße 2, 6060 Hall in Tirol; INVIBE Innsbruck Tivoli: Stadionstraße 1, 6020 Innsbruck; INVIBE Innsbruck West: Mitterweg 16, 6020 Innsbruck; INVIBE Kitzbühel: Jochberger Straße 98, 6370 Kitzbühel; INVIBE Kufstein: Salurner Straße 22, 6330 Kufstein; INVIBE Ried: Ärztehaus 51, 6531 Ried; INVIBE Schwaz: Bahnhofstraße 16, 6130 Schwaz; INVIBE Schwaz Urban: Spornbergerstraße 1, 6130 Schwaz; INVIBE St. Johann in Tirol: Mauthfeld 12, 6380 St. Johann in Tirol; INVIBE Tarrenz: Hauptstraße 78, 6464 Tarrenz; INVIBE Telfs: Obermarktstraße 41, 6410 Telfs; INVIBE Völs: Cytastraße 7, 6176 Völs; INVIBE Volders: Kreuzbichl 5, 6111 Volders; INVIBE Wörgl: Salzburger Straße 32/M4, 6300 Wörgl; INVIBE Zams: Hauptplatz 4, 6511 Zams", lat: nil, lon: nil, locations: [BonusLocation(id: "axams", name: "INVIBE Axams", address: "Innsbrucker Straße 80, 6094 Axams", lat: nil, lon: nil), BonusLocation(id: "brixlegg", name: "INVIBE Brixlegg", address: "Niederfeldweg 9c, 6230 Brixlegg", lat: nil, lon: nil), BonusLocation(id: "fiss", name: "INVIBE Fiss", address: "Fisser Straße 42/1, 6533 Fiss", lat: nil, lon: nil), BonusLocation(id: "fuegen", name: "INVIBE Fügen", address: "Zillertalstraße 31, 6263 Fügen", lat: nil, lon: nil), BonusLocation(id: "hall", name: "INVIBE Hall in Tirol", address: "Behaimstraße 2, 6060 Hall in Tirol", lat: nil, lon: nil), BonusLocation(id: "tivoli", name: "INVIBE Innsbruck Tivoli", address: "Stadionstraße 1, 6020 Innsbruck", lat: nil, lon: nil), BonusLocation(id: "innsbruck-west", name: "INVIBE Innsbruck West", address: "Mitterweg 16, 6020 Innsbruck", lat: nil, lon: nil), BonusLocation(id: "kitzbuehel", name: "INVIBE Kitzbühel", address: "Jochberger Straße 98, 6370 Kitzbühel", lat: nil, lon: nil), BonusLocation(id: "kufstein", name: "INVIBE Kufstein", address: "Salurner Straße 22, 6330 Kufstein", lat: nil, lon: nil), BonusLocation(id: "ried", name: "INVIBE Ried", address: "Ärztehaus 51, 6531 Ried", lat: nil, lon: nil), BonusLocation(id: "schwaz", name: "INVIBE Schwaz", address: "Bahnhofstraße 16, 6130 Schwaz", lat: nil, lon: nil), BonusLocation(id: "schwaz-urban", name: "INVIBE Schwaz Urban", address: "Spornbergerstraße 1, 6130 Schwaz", lat: nil, lon: nil), BonusLocation(id: "st-johann", name: "INVIBE St. Johann in Tirol", address: "Mauthfeld 12, 6380 St. Johann in Tirol", lat: nil, lon: nil), BonusLocation(id: "tarrenz", name: "INVIBE Tarrenz", address: "Hauptstraße 78, 6464 Tarrenz", lat: nil, lon: nil), BonusLocation(id: "telfs", name: "INVIBE Telfs", address: "Obermarktstraße 41, 6410 Telfs", lat: nil, lon: nil), BonusLocation(id: "voels", name: "INVIBE Völs", address: "Cytastraße 7, 6176 Völs", lat: nil, lon: nil), BonusLocation(id: "volders", name: "INVIBE Volders", address: "Kreuzbichl 5, 6111 Volders", lat: nil, lon: nil), BonusLocation(id: "woergl", name: "INVIBE Wörgl", address: "Salzburger Straße 32/M4, 6300 Wörgl", lat: nil, lon: nil), BonusLocation(id: "zams", name: "INVIBE Zams", address: "Hauptplatz 4, 6511 Zams", lat: nil, lon: nil)], locationType: "physical"),
        .init(name: "Casinos Innsbruck / Seefeld / Kitzbühel", discount: "15 %", detail: "15 % Bonus laut aktueller Freizeitticket-Seite. Begrüßungsjetons im Wert von € 30,- um € 23,- und ein Glas Sekt bzw. eine alkoholfreie Alternative. 3x einzulösen in den Casinos Innsbruck, Seefeld und Kitzbühel. Nicht mit anderen Aktionen & Packages kombinierbar.", category: "Erlebnis", code: nil, website: "https://www.casinos.at", address: "Casino Innsbruck: Salurner Straße 15, 6020 Innsbruck; Casino Seefeld: Bahnhofstraße 124, 6100 Seefeld in Tirol; Casino Kitzbühel: Hinterstadt 24, 6370 Kitzbühel", lat: 47.262114, lon: 11.3963574, maxUses: 3, locations: [BonusLocation(id: "innsbruck", name: "Casino Innsbruck", address: "Salurner Straße 15, 6020 Innsbruck", lat: 47.262114, lon: 11.3963574), BonusLocation(id: "seefeld", name: "Casino Seefeld", address: "Bahnhofstraße 124, 6100 Seefeld in Tirol", lat: 47.3291479, lon: 11.1884722), BonusLocation(id: "kitzbuehel", name: "Casino Kitzbühel", address: "Hinterstadt 24, 6370 Kitzbühel", lat: 47.4458813, lon: 12.390489)], locationType: "physical"),
        .init(name: "Air 4 You Tandemflüge", discount: "€ 20,-", detail: "€ 20,- Rabatt auf deinen Gleitschirm-Tandemflug im Stubaital.", category: "Erlebnis", code: nil, website: "https://www.air4you.at", address: "Moos 12, 6167 Neustift im Stubaital", lat: 47.1085, lon: 11.306, locationType: "physical"),
        .init(name: "METROPOL – Tirols Multiplex", discount: "20 %", detail: "20 % Rabatt auf den Vollpreis deines Kinotickets.", category: "Kultur", code: nil, website: "https://www.metropol-kino.at", address: "METROPOL Innsbruck: Innstraße 5, 6020 Innsbruck", lat: 47.269121, lon: 11.390337, locations: [BonusLocation(id: "innsbruck", name: "METROPOL Innsbruck", address: "Innstraße 5, 6020 Innsbruck", lat: 47.269121, lon: 11.390337)], locationType: "physical"),
        .init(name: "Body & Soul", discount: "10 %", detail: "10 % auf alle Tarife bei einer Neu-Mitgliedschaft und die Aufnahmegebühr gratis (statt € 99).", category: "Sport", code: nil, website: "https://www.bodyandsoul.at", address: "Mitterweg 16, 6020 Innsbruck", lat: 47.2642, lon: 11.3731, locationType: "physical"),
        .init(name: "FLIP LAB Innsbruck", discount: "€ 3,-", detail: "3 € Rabatt auf deine FLIPTIME. Bei Onlinebuchungen Code verwenden.", category: "Erlebnis", code: "FTT2021", website: "https://www.fliplab.at/innsbruck", address: "FLIP LAB Innsbruck: Landesstraße 3, 6176 Völs", lat: 47.2549637, lon: 11.3272575, locations: [BonusLocation(id: "voels", name: "FLIP LAB Innsbruck", address: "Landesstraße 3, 6176 Völs", lat: 47.2549637, lon: 11.3272575)], locationType: "physical"),
        .init(name: "Bewegung berührt", discount: "15 %", detail: "15 % Rabatt auf Massagen und die angebotenen Kurse.", category: "Wellness", code: nil, website: "https://bewegung-beruehrt.at/", address: "Tirol (Online Buchung)", lat: nil, lon: nil, locationType: "unknown"),
        .init(name: "Golfschule Seefeld", discount: "20 %", detail: "20 % Rabatt auf alle Gruppenkurse.", category: "Sport", code: nil, website: "https://www.seefeldgolf.com", address: "Reitherspitzstraße 632, 6100 Seefeld in Tirol", lat: 47.3323, lon: 11.1925, locationType: "physical"),
        .init(name: "Naturmentalcoaching", discount: "20 %", detail: "20 % Rabatt auf alle Produkte in der Rubrik Naturmentalcoach im Onlineshop.", category: "Wellness", code: "5b1fb85", website: "https://www.naturmentalcoach.com", address: "Online", lat: nil, lon: nil, locations: [], locationType: "online"),
        .init(name: "Banger Park Scharnitz", discount: "3h-Pass für € 35,-", detail: "3-Stunden-Pass für den Banger Park Scharnitz um € 35 (statt € 50).", category: "Erlebnis", code: nil, website: "https://www.bangerpark.com", address: "Innsbrucker Str. 367, 6108 Scharnitz", lat: 47.389, lon: 11.265, locationType: "physical"),
        .init(name: "THE FLYING SOFA", discount: "10 %", detail: "10 % Rabatt auf alle Gästeflüge (Rund- und Taxiflüge vom Innsbruck Airport).", category: "Erlebnis", code: nil, website: "https://www.theflyingsofa.at", address: "Fürstenweg 180 (Flughafen), 6020 Innsbruck", lat: 47.2596, lon: 11.3485, locationType: "physical"),
        .init(name: "Up Stream Surfing", discount: "20 %", detail: "20 % Rabatt auf eine Up Stream Surfing Session. Ausgenommen reduzierte Leistungen/Gutscheine.", category: "Sport", code: "Freizeitticket2021", website: "https://www.upstreamsurfing.com", address: "Kranebitter Allee, 6020 Innsbruck", lat: 47.262, lon: 11.343, locationType: "physical"),
        .init(name: "Inntour Active Holidays", discount: "12 %", detail: "12 % Rabatt auf alle buchbaren Radreisen (ausgenommen Halbpension, Radverleih etc.).", category: "Erlebnis", code: nil, website: "https://www.inntour.at", address: "Online Buchung", lat: nil, lon: nil, locationType: "unknown"),
        .init(name: "Bootsvermietung & Rafting Innsbruck", discount: "10 %", detail: "10% Rabatt auf deine Online-Buchung für Mietboote (Naturgebiet des Inn).", category: "Erlebnis", code: "Freizeitticket", website: "https://www.mietboot.at", address: "Innsbruck (Inn)", lat: nil, lon: nil, locationType: "unknown"),
        .init(name: "Bergschule Tirol – Seefeld", discount: "15 %", detail: "15 % Rabatt auf Aktivitäten wie Biketouren, Wanderungen, Klettersteige, Canyoning, Rafting, Paragleiten uvm.", category: "Erlebnis", code: nil, website: "https://www.bergschule-tirol.at", address: "Olympiastraße, 6100 Seefeld in Tirol", lat: 47.329, lon: 11.189, locationType: "physical"),
        .init(name: "Malkurse mit Silvia Paizoni", discount: "10 %", detail: "10 % Rabatt auf die angebotenen Kurse beim ausgebildeten Bob Ross® Instruktor.", category: "Kultur", code: nil, website: "https://www.malkurse-tirol.at", address: "Innsbruck", lat: nil, lon: nil, locationType: "unknown"),
        .init(name: "ACON Trampoline", discount: "5 %", detail: "5 % Ermäßigung sowie kostenlose Zustellung nach Hause beim Kauf eines ACON Trampolins oder Sportartikels. Bei Selbstabholung im Airparc Stubai oder Zillertal ist der Tageszutritt an diesem Tag kostenlos.", category: "Einkaufen", code: nil, website: "https://acon24.at", address: "ACON Abholung – AIRPARC Stubai: Telfer Landesstraße 1, 6165 Telfes im Stubai; ACON Abholung – AIRPARC Zillertal: Gewerbestraße 6, 6272 Kaltenbach", lat: 47.160662, lon: 11.3551086, locations: [BonusLocation(id: "stubai", name: "ACON Abholung – AIRPARC Stubai", address: "Telfer Landesstraße 1, 6165 Telfes im Stubai", lat: 47.160662, lon: 11.3551086), BonusLocation(id: "zillertal", name: "ACON Abholung – AIRPARC Zillertal", address: "Gewerbestraße 6, 6272 Kaltenbach", lat: 47.2896627, lon: 11.8754628)], locationType: "mixed"),
        .init(name: "MONS ROYALE STORE INNSBRUCK", discount: "15 %", detail: "15% Rabatt auf nicht reduzierte Ware im Mons Royale Store Innsbruck.", category: "Einkaufen", code: nil, website: "https://eu.monsroyale.com", address: "Maria-Theresien-Straße 42, 6020 Innsbruck", lat: 47.2642, lon: 11.3948, locationType: "physical"),
        .init(name: "CORTHEA CONCEPT STORE", discount: "10 %", detail: "Preisvorteil von 10 % im CORTHEA Concept Store auf das gesamte Sortiment (vor Ort oder online für Supplements).", category: "Einkaufen", code: "FREIZEIT10", website: "https://www.corthea.com", address: "Erlerstraße 4, 6020 Innsbruck", lat: 47.2667, lon: 11.3957, locationType: "physical"),
        .init(name: "Sport Stubai", discount: "10 %", detail: "10 % Rabatt auf Verleih (Winter) und Verkauf (ausg. reduzierte Ware, Gutscheine) in Neustift.", category: "Einkaufen", code: nil, website: "https://www.sportstubai.at", address: "Dorf 3, 6167 Neustift im Stubaital", lat: 47.11, lon: 11.3065, locationType: "physical"),
        .init(name: "Melon Optics", discount: "10 %", detail: "10 % Rabatt im Melon Optics Flagship Store am Adolf-Pichler-Platz auf das gesamte Sortiment.", category: "Einkaufen", code: nil, website: "https://www.melonoptics.com", address: "Adolf-Pichler-Platz, 6020 Innsbruck", lat: 47.2651, lon: 11.3917, locationType: "physical"),
        .init(name: "Odlo Store Innsbruck", discount: "10 %", detail: "10% Rabatt auf nicht reduzierte Ware in der Maria-Theresien-Straße.", category: "Einkaufen", code: nil, website: "https://www.odlo.com", address: "Maria-Theresien-Straße 57, 6020 Innsbruck", lat: 47.2635, lon: 11.3952, locationType: "physical"),
        .init(name: "Eleonto", discount: "15 %", detail: "15 % Rabatt beim Tiroler Online Elektronik-Spezialist.", category: "Einkaufen", code: "FZTELEONTO23", website: "https://www.eleonto.com", address: "Online", lat: nil, lon: nil, locations: [], locationType: "online"),
        .init(name: "Milo Action Communicator", discount: "5 %", detail: "5 % Rabatt auf das Walkie-Talkie für Outdoor und Action Fans.", category: "Einkaufen", code: "FZTMILO23", website: "https://www.okmilo.com", address: "Online", lat: nil, lon: nil, locations: [], locationType: "online"),
        .init(name: "bolting.eu Klettershop Innsbruck", discount: "10 %", detail: "10 % Rabatt auf das Sortiment bzw. 5 % Rabatt auf Kletterseile (ausg. rabattierte Artikel, Lebensmittel, Bücher und Gutscheine).", category: "Einkaufen", code: nil, website: "https://www.bolting.eu", address: "Andechsstraße 85, 6020 Innsbruck", lat: 47.2685, lon: 11.4172, locationType: "physical"),
        .init(name: "DELAYON Eyewear", discount: "20 %", detail: "20% Rabatt auf alle Produkte (ausgenommen Outlet).", category: "Einkaufen", code: "FZT20", website: "https://www.delayon-eyewear.at", address: "Online", lat: nil, lon: nil, locations: [], locationType: "online"),
        .init(name: "Appelt Juwelen", discount: "10 %", detail: "10 % Rabatt auf deinen funkelnden Einkauf in Innsbruck und Fulpmes.", category: "Einkaufen", code: nil, website: "https://www.appelt.at", address: "Appelt Rathausgalerien Innsbruck: Maria-Theresien-Straße 18, 6020 Innsbruck; Appelt Fulpmes: Riehlstraße 1, 6166 Fulpmes", lat: 47.26547021947279, lon: 11.391100816214122, locations: [BonusLocation(id: "innsbruck", name: "Appelt Rathausgalerien Innsbruck", address: "Maria-Theresien-Straße 18, 6020 Innsbruck", lat: 47.26547021947279, lon: 11.391100816214122), BonusLocation(id: "fulpmes", name: "Appelt Fulpmes", address: "Riehlstraße 1, 6166 Fulpmes", lat: 47.15246202723082, lon: 11.346243216212097)], locationType: "physical"),
        .init(name: "Burton Store Innsbruck", discount: "10 %", detail: "10 % Rabatt auf das gesamte Angebot im Burton Flagshipstore (Haller Straße).", category: "Einkaufen", code: nil, website: "https://www.burton.com", address: "Haller Straße 111, 6020 Innsbruck", lat: 47.273, lon: 11.4285, locationType: "physical"),
        .init(name: "Naturprodukte aus Tirol", discount: "20 %", detail: "20 % Rabatt auf alle Produkte im Onlineshop.", category: "Einkaufen", code: "18582a3", website: "https://www.naturprodukte-tirol.com", address: "Online", lat: nil, lon: nil, locations: [], locationType: "online"),
        .init(name: "INTERSPORT OKAY - 3x in Innsbruck", discount: "10 %", detail: "10 % Rabatt auf Ski- und Snowboard Textilien (Kaufhaus Tyrol, Landhausplatz, Cyta).", category: "Einkaufen", code: nil, website: "https://www.intersport-okay.at", address: "INTERSPORT OKAY Kaufhaus Tyrol: Maria-Theresien-Straße 31, 6020 Innsbruck; INTERSPORT OKAY Landhausplatz: Maria-Theresien-Straße 47, 6020 Innsbruck; INTERSPORT OKAY Cyta: Cytastraße 22, 6176 Völs", lat: nil, lon: nil, locations: [BonusLocation(id: "kaufhaus-tyrol", name: "INTERSPORT OKAY Kaufhaus Tyrol", address: "Maria-Theresien-Straße 31, 6020 Innsbruck", lat: nil, lon: nil), BonusLocation(id: "landhausplatz", name: "INTERSPORT OKAY Landhausplatz", address: "Maria-Theresien-Straße 47, 6020 Innsbruck", lat: nil, lon: nil), BonusLocation(id: "cyta", name: "INTERSPORT OKAY Cyta", address: "Cytastraße 22, 6176 Völs", lat: nil, lon: nil)], locationType: "physical"),
        .init(name: "Weinshoptirol", discount: "10 %", detail: "10 % Rabatt auf alle Online-Bestellungen.", category: "Einkaufen", code: "Freizeitticket", website: "https://www.weinshoptirol.at", address: "Online", lat: nil, lon: nil, locations: [], locationType: "online"),
        .init(name: "Matadorworld", discount: "bis zu 10 %", detail: "10 % auf Textilware und 7 % auf Hartware wie Helme, Brillen, Schuhe usw. (ausg. reduzierte Ware).", category: "Einkaufen", code: nil, website: "https://www.matadorworld.com", address: "Online", lat: nil, lon: nil, locations: [], locationType: "online"),
        .init(name: "Rossignol", discount: "10 %", detail: "10 % auf das gesamte Sortiment im Onlineshop.", category: "Einkaufen", code: "ROSSIGNOLINNSBRUCK", website: "https://www.rossignol.com", address: "Online", lat: nil, lon: nil, locations: [], locationType: "online"),
        .init(name: "Sport Baumgartner Völs", discount: "15 %", detail: "15% auf Bekleidung, Helme und Rucksäcke (ausgenommen bereits reduzierte Ware).", category: "Einkaufen", code: nil, website: "https://www.sport-baumgartner.at", address: "Bahnhofstraße 10, 6176 Völs", lat: 47.2562, lon: 11.3255, locationType: "physical"),
        .init(name: "Sport Bartl", discount: "10 %", detail: "10% Rabatt auf das gesamte, reguläre Sortiment (ausgenommen American Football Artikel).", category: "Einkaufen", code: nil, website: "https://www.sport-bartl.at", address: "Pradler Straße 45, 6020 Innsbruck", lat: 47.2653, lon: 11.4087, locationType: "physical"),
        .init(name: "Daniel Haslwanter Fotografie", discount: "15 %", detail: "15 % Ermäßigung auf Familien- und Couple-Shootings. Nicht mit anderen Rabatten kombinierbar.", category: "Erlebnis", code: nil, website: nil, address: nil, lat: nil, lon: nil, locationType: "unknown"),
        .init(name: "InSALT – Salzraum Tirol", discount: "10 %", detail: "10 % Ermäßigung auf Einzelsitzungen bei InSALT. Nicht mit anderen Rabatten, Aktionen oder Karten kombinierbar.", category: "Wellness", code: nil, website: "https://www.insalt.at/", address: "InSALT Salzraum Tirol: Stublerfeld 25, 6123 Terfens (Vomperbach)", lat: 47.324806, lon: 11.675543, locations: [BonusLocation(id: "terfens", name: "InSALT Salzraum Tirol", address: "Stublerfeld 25, 6123 Terfens (Vomperbach)", lat: 47.324806, lon: 11.675543)], locationType: "physical"),
        .init(name: "Silvretta Therme Ischgl", discount: "10 %", detail: "10 % Rabatt auf alle regulären Eintritts- und Nachzahltarife für Therme (Badewelt), Sauna und Kombi-Tickets an der Thermenkassa in Ischgl. Keine Doppelrabattierungen, nicht online einlösbar. Gültig von 01.10. bis 25.11.2026.", category: "Wellness", code: nil, website: "https://www.silvrettatherme.at/", address: "Silvretta Therme Ischgl: Brandweg 2, 6561 Ischgl", lat: 47.0132695, lon: 10.2888147, locations: [BonusLocation(id: "ischgl", name: "Silvretta Therme Ischgl", address: "Brandweg 2, 6561 Ischgl", lat: 47.0132695, lon: 10.2888147)], locationType: "physical"),
        .init(name: "IBSF Bob und Skeleton Doppelweltcup", discount: "1+1", detail: "1+1 Gratis-Ticket an der Tageskassa gegen Vorlage des Freizeittickets für den IBSF Bob und Skeleton Doppelweltcup vom 04.–06.12.2026 sowie 10.–13.12.2026.", category: "Sport", code: nil, website: nil, address: "Olympia Eiskanal Innsbruck-Igls: Heiligwasserwiese 1, 6080 Innsbruck-Igls", lat: nil, lon: nil, locations: [BonusLocation(id: "igls", name: "Olympia Eiskanal Innsbruck-Igls", address: "Heiligwasserwiese 1, 6080 Innsbruck-Igls", lat: nil, lon: nil)], locationType: "physical"),
        .init(name: "Vapiano", discount: "10 %", detail: "10 % Rabatt auf Speisen und Getränke im Restaurant für Freizeitticketbesitzer. Nicht mit anderen Rabatten kombinierbar.", category: "Einkaufen", code: nil, website: "https://www.vapiano.at", address: "VAPIANO Innsbruck Triumphpforte: Leopoldstraße 1, 6020 Innsbruck", lat: nil, lon: nil, locations: [BonusLocation(id: "innsbruck-triumphpforte", name: "VAPIANO Innsbruck Triumphpforte", address: "Leopoldstraße 1, 6020 Innsbruck", lat: nil, lon: nil)], locationType: "physical")
    ]
    static var categories: [String] { Array(Set(all.map { $0.category })).sorted() }
}

struct BonusPartnersView: View {
    @Environment(\.theme) var theme
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var store = BonusStore.shared
    @Query private var bonusVisits: [BonusVisit]
    @State private var filter: String? = nil
    @State private var searchText = ""
    @AppStorage("bonusFavoritesOnly") private var favoritesOnly = false

    private var candidates: [BonusPartner] {
        store.partners.filter { partner in
            guard !favoritesOnly || settings.isBonusFavorite(partner.name) else { return false }
            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            return query.isEmpty || partner.name.localizedCaseInsensitiveContains(query)
                || partner.detail.localizedCaseInsensitiveContains(query)
                || partner.discount.localizedCaseInsensitiveContains(query)
                || partner.category.localizedCaseInsensitiveContains(query)
                || partner.resolvedLocations.contains { location in
                    location.name.localizedCaseInsensitiveContains(query)
                        || (location.address?.localizedCaseInsensitiveContains(query) ?? false)
                }
        }
    }
    private var filtered: [BonusPartner] { candidates.filter { filter == nil || $0.category == filter } }
    private func count(for category: String?) -> Int {
        candidates.filter { category == nil || $0.category == category }.count
    }
    private var seasonVisits: [BonusVisit] {
        bonusVisits.filter { SeasonManager.isInCurrentSeason($0.date, settings: settings) }
    }
    private var totalBonusSaved: Double { BonusAmounts.total(seasonVisits.map { $0.savedAmount }) }
    private var previousSaved: Double {
        let start = SeasonManager.currentStart(settings: settings)
        return BonusAmounts.total(bonusVisits.filter { $0.date < start }.map { $0.savedAmount })
    }
    private var usedPartnerCount: Int { Set(seasonVisits.map { AppSettings.bonusFavoriteKey($0.partnerName) }).count }
    private var usageSummaries: [String: BonusUsageSummary] {
        Dictionary(grouping: seasonVisits) { AppSettings.bonusFavoriteKey($0.partnerName) }
            .mapValues { BonusUsageSummary(count: $0.count, saved: BonusAmounts.total($0.map { $0.savedAmount })) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    summaryHeader
                    Toggle(isOn: $favoritesOnly) {
                        Label("favorites_only", systemImage: "heart.fill").foregroundStyle(.pink)
                    }
                    .tint(.pink).padding(12).glassCard(corner: 16)
                    categoryBar
                    partnerList
                    Text("bonus_disclaimer").font(.caption2).foregroundStyle(.secondary).padding(.top, 4)
                }
                .padding()
            }
            .navigationTitle("bonus_nav_title")
            .searchable(text: $searchText, prompt: Text("bonus_search_prompt"))
            .background(AppBackground())
        }
    }

    private var categoryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                categoryChip(title: Text("filter_all"), value: nil, count: count(for: nil))
                ForEach(store.categories, id: \.self) { category in
                    categoryChip(title: Text(LocalizedStringKey(category)), value: category, count: count(for: category))
                }
            }.padding(.horizontal, 2)
        }
    }

    @ViewBuilder
    private var partnerList: some View {
        let summaries = usageSummaries
        if filtered.isEmpty {
            emptyState
        } else {
            Text(String(format: NSLocalizedString("bonus_result_count %d", comment: ""), filtered.count))
                .font(.caption).foregroundStyle(.secondary)
            ForEach(Array(filtered.enumerated()), id: \.element.id) { index, partner in
                BonusPartnerRow(partner: partner,
                                usage: summaries[AppSettings.bonusFavoriteKey(partner.name)] ?? BonusUsageSummary())
                if AdPlacement.showsAd(after: index, total: filtered.count, every: 12) {
                    InlineAdRow(slot: .bonus, position: index)
                }
            }
        }
    }

    private var summaryHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "tag.fill").font(.title2).foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(theme.sunset, in: RoundedRectangle(cornerRadius: 12))
                Text("bonus_intro").font(.subheadline).foregroundStyle(.secondary)
            }
            Divider()
            Text(String(format: NSLocalizedString("current_ticket_season %@", comment: ""),
                        SeasonManager.label(for: SeasonManager.currentStart(settings: settings))))
                .font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .top) {
                statBlock(value: BonusAmounts.format(totalBonusSaved), label: "bonus_stat_saved", color: theme.success)
                statBlock(value: "\(usedPartnerCount)", label: "bonus_stat_used", color: theme.c2)
                statBlock(value: "\(store.partners.count)", label: "bonus_stat_total", color: .secondary)
            }
            if previousSaved != 0 {
                Text(String(format: NSLocalizedString("bonus_previous_saved %@", comment: ""), BonusAmounts.format(previousSaved)))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("bonus_totals_filter_hint").font(.caption2).foregroundStyle(.secondary)
        }
        .padding().glassCard(corner: 18)
    }

    private func statBlock(value: String, label: LocalizedStringKey, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.headline).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.65)
            Text(label).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity)
    }

    private func categoryChip(title: Text, value: String?, count: Int) -> some View {
        let active = filter == value
        return Button {
            withAnimation(.easeInOut(duration: 0.15)) { filter = value }
        } label: {
            HStack(spacing: 5) {
                title.font(.caption.weight(.medium))
                Text("\(count)").font(.caption2.weight(.semibold))
                    .padding(.horizontal, 6).padding(.vertical, 1)
                    .background(active ? Color.white.opacity(0.25) : theme.c1.opacity(0.15), in: Capsule())
            }
            .padding(.horizontal, 11).padding(.vertical, 7)
            .background(active ? AnyShapeStyle(theme.heroRich) : AnyShapeStyle(.ultraThinMaterial), in: Capsule())
            .foregroundStyle(active ? Color.white : Color.primary)
            .contentShape(Capsule())
        }.buttonStyle(.plain)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: favoritesOnly ? "heart" : "magnifyingglass")
                .font(.system(size: 34)).foregroundStyle(.secondary)
            Text(favoritesOnly ? "bonus_no_favorites_results" : "bonus_no_results")
                .font(.subheadline.weight(.medium))
            Text(favoritesOnly ? "bonus_favorites_hint" : "bonus_no_results_hint")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button {
                filter = nil; searchText = ""; favoritesOnly = false
            } label: {
                Text("bonus_reset_filter").font(.caption.weight(.semibold))
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(theme.c1.opacity(0.15), in: Capsule())
            }.buttonStyle(.plain)
        }.frame(maxWidth: .infinity).padding(.vertical, 40)
    }
}

struct BonusUsageSummary {
    var count: Int = 0
    var saved: Double = 0
}

/// The favorite button is outside the navigation link so it never opens the detail page.
struct BonusPartnerRow: View {
    @EnvironmentObject private var settings: AppSettings
    let partner: BonusPartner
    let usage: BonusUsageSummary

    var body: some View {
        HStack(spacing: 6) {
            NavigationLink { BonusDetailView(partner: partner) } label: {
                BonusCard(partner: partner, usage: usage)
            }.buttonStyle(.plain)
            Button { settings.toggleBonusFavorite(partner.name) } label: {
                Image(systemName: settings.isBonusFavorite(partner.name) ? "heart.fill" : "heart")
                    .font(.title3).foregroundStyle(.pink)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(settings.isBonusFavorite(partner.name) ? "favorite_remove" : "favorite_add"))
        }.padding().glassCard(corner: 18)
    }
}

struct BonusCard: View {
    @Environment(\.theme) var theme
    let partner: BonusPartner
    let usage: BonusUsageSummary
    private var isUsedUp: Bool { partner.maxUses > 0 && usage.count >= partner.maxUses }

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                Text(partner.name).font(.headline).lineLimit(2)
                    .foregroundStyle(.primary).strikethrough(isUsedUp, color: .secondary)
                Text(LocalizedStringKey(partner.category)).font(.caption).foregroundStyle(.secondary)
                if usage.count > 0 {
                    Text(String(format: NSLocalizedString("bonus_saved_amount %@", comment: ""), BonusAmounts.format(usage.saved)))
                        .font(.caption.weight(.semibold)).foregroundStyle(theme.success)
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 5) {
                if isUsedUp {
                    Text("bonus_used_up").font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .background(Color.orange.opacity(0.18), in: Capsule()).foregroundStyle(.orange)
                } else {
                    Text(partner.discount).font(.caption.weight(.semibold)).multilineTextAlignment(.trailing)
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .background(theme.successGrad, in: RoundedRectangle(cornerRadius: 10)).foregroundStyle(.white)
                }
                if partner.maxUses > 0 {
                    Text("\(usage.count)/\(partner.maxUses)").font(.caption2).foregroundStyle(.secondary)
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
    }
}

struct BonusDetailView: View {
    @Environment(\.theme) var theme
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.modelContext) private var context
    let partner: BonusPartner
    var initialLocationID: String? = nil
    @State private var selectedLocationID: String?
    @State private var routeLocation: BonusLocation?
    @State private var copied = false
    @State private var showLogSheet = false
    @State private var editingVisit: BonusVisit?
    @Query private var allBonusVisits: [BonusVisit]

    /// Vollständige Historie (wird in der Liste angezeigt).
    private var myVisits: [BonusVisit] {
        allBonusVisits.filter { AppSettings.bonusFavoriteKey($0.partnerName) == AppSettings.bonusFavoriteKey(partner.name) }.sorted { $0.date > $1.date }
    }
    /// Nur die laufende Saison – maßgeblich für das Kontingent.
    private var seasonVisits: [BonusVisit] {
        myVisits.filter { SeasonManager.isInCurrentSeason($0.date, settings: settings) }
    }
    private var totalSaved: Double { BonusAmounts.total(seasonVisits.map { $0.savedAmount }) }
    private var previousVisits: [BonusVisit] {
        let start = SeasonManager.currentStart(settings: settings)
        return myVisits.filter { $0.date < start }
    }

    private func openApple(_ coord: CLLocationCoordinate2D) {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: coord))
        item.name = partner.name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
    }
    private func openGoogle(_ coord: CLLocationCoordinate2D) {
        if let appURL = URL(string: "comgooglemaps://?daddr=\(coord.latitude),\(coord.longitude)&directionsmode=driving"),
           UIApplication.shared.canOpenURL(appURL) {
            UIApplication.shared.open(appURL)
        } else if let webURL = URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(coord.latitude),\(coord.longitude)") {
            UIApplication.shared.open(webURL)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                // Header
                VStack(spacing: 10) {
                    Text(partner.discount).font(.system(size: 38, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text(partner.name).font(.headline).foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity).padding(28)
                .background(theme.sunset, in: RoundedRectangle(cornerRadius: 26, style: .continuous))

                // Details
                Text(partner.detail).font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading).padding().glassCard()

                // Code
                if let code = partner.code {
                    Button {
                        UIPasteboard.general.string = code
                        withAnimation { copied = true }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { withAnimation { copied = false } }
                    } label: {
                        HStack {
                            Label("bonus_code", systemImage: "ticket.fill")
                            Spacer()
                            Text(copied ? NSLocalizedString("code_copied", comment: "") : code).bold()
                            Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        }
                        .padding().glassCard()
                    }.buttonStyle(.plain)
                }

                trackingCard

                if !partner.resolvedLocations.isEmpty { locationsCard }

                // Website
                if let web = partner.website, let url = URL(string: web) {
                    Link(destination: url) {
                        Label("open_website", systemImage: "safari")
                            .frame(maxWidth: .infinity, alignment: .leading).padding().glassCard()
                    }
                }

                Text("bonus_disclaimer").font(.caption2).foregroundStyle(.secondary)
            }
            .padding()
        }
        .navigationTitle(partner.name)
        .navigationBarTitleDisplayMode(.inline)
        .background(AppBackground())
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { settings.toggleBonusFavorite(partner.name) } label: {
                    Image(systemName: settings.isBonusFavorite(partner.name) ? "heart.fill" : "heart")
                        .foregroundStyle(.pink)
                }
                .accessibilityLabel(Text(settings.isBonusFavorite(partner.name) ? "favorite_remove" : "favorite_add"))
            }
        }
        .sheet(isPresented: $showLogSheet) {
            BonusLogSheet(partnerName: partner.name, maxUses: partner.maxUses)
        }
        .sheet(item: $editingVisit) { visit in
            BonusVisitEditView(visit: visit)
        }
    }
    private var selectedPartnerLocation: BonusLocation? {
        let locations = partner.resolvedLocations
        let requestedID = selectedLocationID ?? initialLocationID
        return locations.first { $0.id == requestedID } ?? locations.first
    }

    private var locationsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("bonus_locations_title").font(.headline)
            if partner.resolvedLocations.count > 1 {
                Picker("bonus_location_choose", selection: Binding(
                    get: { selectedPartnerLocation?.id ?? "" },
                    set: { selectedLocationID = $0 }
                )) {
                    ForEach(partner.resolvedLocations) { location in
                        Text(location.name).tag(location.id)
                    }
                }
                .pickerStyle(.menu)
            }
            if let place = selectedPartnerLocation {
                if let address = place.address, !address.isEmpty {
                    Label(address, systemImage: "mappin.circle.fill")
                        .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
                if let coordinate = place.coordinate {
                    Map(initialPosition: .region(MKCoordinateRegion(
                        center: coordinate, span: MKCoordinateSpan(latitudeDelta: 0.025, longitudeDelta: 0.025)))) {
                        Marker(place.name, coordinate: coordinate).tint(theme.c2)
                    }
                    .id(place.id)
                    .frame(height: 160).allowsHitTesting(false)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    Button { routeLocation = place } label: {
                        Label("route_there", systemImage: "car.fill")
                    }
                } else {
                    Text("bonus_location_pending").font(.caption).foregroundStyle(.secondary)
                    if let address = place.address, !address.isEmpty {
                        Button { searchLocation(place) } label: {
                            Label("bonus_location_search", systemImage: "map")
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding().glassCard()
        .sheet(item: $routeLocation) { place in
            if let coordinate = place.coordinate {
                RouteChooserSheet(name: place.name, lat: coordinate.latitude, lon: coordinate.longitude)
            }
        }
    }

    private func searchLocation(_ place: BonusLocation) {
        var components = URLComponents(string: "https://maps.apple.com/")
        components?.queryItems = [URLQueryItem(name: "q", value: place.name + " " + (place.address ?? ""))]
        if let url = components?.url { UIApplication.shared.open(url) }
    }

    private var trackingCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("bonus_track_title").font(.headline)
            Text(String(format: NSLocalizedString("current_ticket_season %@", comment: ""),
                        SeasonManager.label(for: SeasonManager.currentStart(settings: settings))))
                .font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("bonus_track_count \(seasonVisits.count)")
                        .font(.caption).foregroundStyle(.secondary)
                    if partner.maxUses > 0 {
                        Text("\(seasonVisits.count)/\(partner.maxUses)").font(.caption.weight(.medium))
                        if seasonVisits.count >= partner.maxUses {
                            Text("bonus_used_up").font(.caption.weight(.semibold)).foregroundStyle(.orange)
                        }
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(BonusAmounts.format(totalSaved)).font(.title3.bold()).foregroundStyle(theme.success)
                    Text("bonus_track_saved").font(.caption2).foregroundStyle(.secondary)
                }
            }
            Button { showLogSheet = true } label: {
                Label("bonus_track_add", systemImage: "plus.circle.fill").frame(maxWidth: .infinity)
            }.buttonStyle(.borderedProminent)
            Divider()
            if seasonVisits.isEmpty {
                Text("bonus_no_uses_current").font(.caption).foregroundStyle(.secondary)
            } else {
                ForEach(seasonVisits) { visit in
                    BonusUsageRow(visit: visit) { editingVisit = visit }
                }
            }
            if !previousVisits.isEmpty {
                DisclosureGroup("bonus_previous_uses") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(String(format: NSLocalizedString("bonus_previous_saved %@", comment: ""),
                                    BonusAmounts.format(BonusAmounts.total(previousVisits.map { $0.savedAmount }))))
                            .font(.caption).foregroundStyle(.secondary)
                        ForEach(previousVisits) { visit in
                            BonusUsageRow(visit: visit) { editingVisit = visit }
                        }
                    }.padding(.top, 8)
                }
            }
        }.padding().glassCard()
    }
}

struct BonusUsageRow: View {
    @Environment(\.theme) private var theme
    let visit: BonusVisit
    let onEdit: () -> Void
    var body: some View {
        Button(action: onEdit) {
            HStack(spacing: 10) {
                if let data = visit.photoData, let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: 38, height: 38).clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    Image(systemName: "tag.fill").foregroundStyle(theme.c2).frame(width: 38, height: 38)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(visit.date, style: .date).font(.subheadline).foregroundStyle(.primary)
                    if !visit.note.isEmpty { Text(visit.note).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer()
                Text(BonusAmounts.format(visit.savedAmount))
                    .font(.subheadline.weight(.medium)).foregroundStyle(theme.success)
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

// Sheet zum Erfassen einer Bonuspartner-Nutzung (Datum, Betrag, Notiz, Foto)
struct BonusLogSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let partnerName: String
    var maxUses: Int = 0
    @Query private var allBonusVisits: [BonusVisit]
    @State private var saveError = false
    private var quotaReached: Bool {
        guard maxUses > 0 else { return false }
        let start = SeasonManager.seasonStart(containing: date)
        let key = AppSettings.bonusFavoriteKey(partnerName)
        return allBonusVisits.filter {
            AppSettings.bonusFavoriteKey($0.partnerName) == key && SeasonManager.contains($0.date, start: start)
        }.count >= maxUses
    }

    @State private var date = Date()
    @State private var amountText = ""
    @State private var note = ""
    @State private var photoItem: PhotosPickerItem?
    @State private var photoData: Data?

    var body: some View {
        NavigationStack {
            Form {
                if quotaReached {
                    Section {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            Text("bonus_quota_saved_zero_hint").font(.caption)
                        }
                    }
                    .listRowBackground(Color.orange.opacity(0.12))
                }
                DatePicker("date_label", selection: $date, displayedComponents: .date)
                Section("bonus_log_saved") {
                    HStack {
                        Text("bonus_amount_label"); Spacer()
                        TextField("0", text: $amountText).keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing).frame(maxWidth: 100)
                    }
                    Text("bonus_log_saved_hint").font(.caption).foregroundStyle(.secondary)
                    if BonusAmounts.parse(amountText) == nil {
                        Text("bonus_amount_invalid").font(.caption).foregroundStyle(.orange)
                    }
                }
                Section("bonus_log_note") {
                    TextField("bonus_log_note_ph", text: $note)
                }
                Section("photo_optional") {
                    if let data = photoData, let img = UIImage(data: data) {
                        Image(uiImage: img).resizable().scaledToFill()
                            .frame(height: 160).frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        Button("remove_photo", role: .destructive) { photoData = nil; photoItem = nil }
                    } else {
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Label("add_photo", systemImage: "photo.badge.plus")
                        }
                    }
                }
            }
            .navigationTitle("bonus_track_add")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .alert("bonus_save_error", isPresented: $saveError) { Button("done", role: .cancel) {} }
            .onChange(of: photoItem) { _, item in
                Task {
                    if let data = try? await item?.loadTransferable(type: Data.self) {
                        photoData = downscale(data)
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("save") { save() }.disabled(BonusAmounts.parse(amountText) == nil)
                }
            }
        }
    }

    private func save() {
        guard let amount = BonusAmounts.parse(amountText) else { return }
        // Kontingent aufgebraucht → weiter erfassen, aber nicht mehr einrechnen.
        let effectiveAmount = quotaReached ? 0 : amount
        let v = BonusVisit(partnerName: partnerName, date: date, savedAmount: effectiveAmount,
                           note: note, photoData: photoData)
        context.insert(v)
        do { try context.save(); dismiss() }
        catch { context.delete(v); saveError = true }
    }

    private func downscale(_ data: Data, maxDimension: CGFloat = 1200) -> Data? {
        guard let img = UIImage(data: data) else { return data }
        let size = img.size
        let scale = min(1, maxDimension / max(size.width, size.height))
        if scale >= 1 { return img.jpegData(compressionQuality: 0.8) ?? data }
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let r = UIGraphicsImageRenderer(size: newSize)
        return r.image { _ in img.draw(in: CGRect(origin: .zero, size: newSize)) }.jpegData(compressionQuality: 0.8)
    }
}

// Bearbeiten einer erfassten Bonuspartner-Nutzung (Datum, Betrag, Notiz, Foto, löschen)
struct BonusVisitEditView: View {
    @Bindable var visit: BonusVisit
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var date = Date()
    @State private var amountText = ""
    @State private var note = ""
    @State private var photoItem: PhotosPickerItem?
    @State private var photoData: Data?
    @State private var showDeleteConfirm = false
    @State private var loaded = false
    @State private var saveError = false

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("date_label", selection: $date, displayedComponents: .date)
                Section("bonus_log_saved") {
                    HStack {
                        Text("bonus_amount_label"); Spacer()
                        TextField("0", text: $amountText).keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing).frame(maxWidth: 100)
                    }
                }
                if BonusAmounts.parse(amountText) == nil {
                    Text("bonus_amount_invalid").font(.caption).foregroundStyle(.orange)
                }
                Section("bonus_log_note") {
                    TextField("bonus_log_note_ph", text: $note)
                }
                Section("photo_optional") {
                    if let data = photoData, let img = UIImage(data: data) {
                        Image(uiImage: img).resizable().scaledToFill()
                            .frame(height: 160).frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        Button("remove_photo", role: .destructive) { photoData = nil; photoItem = nil }
                    } else {
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Label("add_photo", systemImage: "photo.badge.plus")
                        }
                    }
                }
                Section {
                    Button(role: .destructive) { showDeleteConfirm = true } label: {
                        Label("delete", systemImage: "trash")
                    }
                }
            }
            .navigationTitle("bonus_edit_title")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .alert("bonus_save_error", isPresented: $saveError) { Button("done", role: .cancel) {} }
            .onAppear {
                guard !loaded else { return }
                date = visit.date
                amountText = visit.savedAmount > 0 ? String(format: "%.2f", visit.savedAmount) : ""
                note = visit.note
                photoData = visit.photoData
                loaded = true
            }
            .onChange(of: photoItem) { _, item in
                Task {
                    if let data = try? await item?.loadTransferable(type: Data.self) {
                        photoData = downscale(data)
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("save") { save() }.disabled(BonusAmounts.parse(amountText) == nil)
                }
            }
            .confirmationDialog("delete_confirm_title", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                Button("delete", role: .destructive) {
                    context.delete(visit)
                    do { try context.save(); dismiss() }
                    catch { context.rollback(); saveError = true }
                }
                Button("cancel", role: .cancel) {}
            }
        }
    }

    private func save() {
        guard let amount = BonusAmounts.parse(amountText) else { return }
        visit.date = date
        visit.savedAmount = amount
        visit.note = note
        visit.photoData = photoData
        do { try context.save(); dismiss() }
        catch { context.rollback(); saveError = true }
    }

    private func downscale(_ data: Data, maxDimension: CGFloat = 1200) -> Data? {
        guard let img = UIImage(data: data) else { return data }
        let size = img.size
        let scale = min(1, maxDimension / max(size.width, size.height))
        if scale >= 1 { return img.jpegData(compressionQuality: 0.8) ?? data }
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let r = UIGraphicsImageRenderer(size: newSize)
        return r.image { _ in img.draw(in: CGRect(origin: .zero, size: newSize)) }.jpegData(compressionQuality: 0.8)
    }
}
