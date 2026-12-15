//
//  Tariffs.swift
//  FreizeitPass
//
//  Offizielle Tarife laut Preise-Übersicht 2026/27 (Vorverkauf 01.–31.10.2026,
//  Normaltarif ab 01.11.2026). Einzel- und Familienpreise.
//  Ticket gültig 01.10.2026 – 30.09.2027. Zzgl. € 3,- Pfand je Keycard.
//  Angaben ohne Gewähr – vor Saison prüfen.
//

import Foundation

struct Tariff: Identifiable, Hashable {
    let id = UUID()
    let group: String        // "Einzelpreise" / "Familienpreise"
    let phase: String        // "Vorverkauf" / "Normaltarif"
    let name: String         // Erwachsene, Kinder, ...
    let info: String         // Jahrgänge / Bedingung
    let price: Double
}

enum TariffData {
    static let all: [Tariff] = [
        // ---- Einzelpreise · Vorverkauf (01.–31.10.2026) ----
        .init(group: "tariff_individual", phase: "tariff_presale", name: "tariff_adult",  info: "Jg. 1962–2002",     price: 789),
        .init(group: "tariff_individual", phase: "tariff_presale", name: "tariff_child",  info: "Jg. 2011 u. jünger", price: 410),
        .init(group: "tariff_individual", phase: "tariff_presale", name: "tariff_youth",  info: "Jg. 2008–2010",     price: 631),
        .init(group: "tariff_individual", phase: "tariff_presale", name: "tariff_u23",    info: "Jg. 2003–2007",     price: 710),
        .init(group: "tariff_individual", phase: "tariff_presale", name: "tariff_senior", info: "Jg. 1961 u. älter", price: 750),
        .init(group: "tariff_individual", phase: "tariff_presale", name: "tariff_disability", info: "GdB/MdE ≥ 60%", price: 592),
        // ---- Einzelpreise · Normaltarif (ab 01.11.2026) ----
        .init(group: "tariff_individual", phase: "tariff_normal", name: "tariff_adult",  info: "Jg. 1962–2002",     price: 908),
        .init(group: "tariff_individual", phase: "tariff_normal", name: "tariff_child",  info: "Jg. 2011 u. jünger", price: 472),
        .init(group: "tariff_individual", phase: "tariff_normal", name: "tariff_youth",  info: "Jg. 2008–2010",     price: 726),
        .init(group: "tariff_individual", phase: "tariff_normal", name: "tariff_u23",    info: "Jg. 2003–2007",     price: 817),
        .init(group: "tariff_individual", phase: "tariff_normal", name: "tariff_senior", info: "Jg. 1961 u. älter", price: 862),
        .init(group: "tariff_individual", phase: "tariff_normal", name: "tariff_disability", info: "GdB/MdE ≥ 60%", price: 681),
        // ---- Familienpreise · Vorverkauf (01.–31.10.2026) ----
        .init(group: "tariff_family", phase: "tariff_presale", name: "tariff_adult", info: "Jg. 1962–2002",     price: 789),
        .init(group: "tariff_family", phase: "tariff_presale", name: "tariff_child", info: "Jg. 2011 u. jünger", price: 155),
        .init(group: "tariff_family", phase: "tariff_presale", name: "tariff_youth", info: "Jg. 2008–2010",     price: 389),
        .init(group: "tariff_family", phase: "tariff_presale", name: "tariff_u23",   info: "Jg. 2003–2007",     price: 511),
        // ---- Familienpreise · Normaltarif (ab 01.11.2026) ----
        .init(group: "tariff_family", phase: "tariff_normal", name: "tariff_adult", info: "Jg. 1962–2002",     price: 908),
        .init(group: "tariff_family", phase: "tariff_normal", name: "tariff_child", info: "Jg. 2011 u. jünger", price: 178),
        .init(group: "tariff_family", phase: "tariff_normal", name: "tariff_youth", info: "Jg. 2008–2010",     price: 447),
        .init(group: "tariff_family", phase: "tariff_normal", name: "tariff_u23",   info: "Jg. 2003–2007",     price: 588),
    ]

    static var groups: [String] { ["tariff_individual", "tariff_family"] }
    static var phases: [String] { ["tariff_presale", "tariff_normal"] }

    static func filtered(group: String, phase: String) -> [Tariff] {
        all.filter { $0.group == group && $0.phase == phase }
    }
}
