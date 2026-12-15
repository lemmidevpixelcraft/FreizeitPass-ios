//
//  WidgetBridge.swift
//  FreizeitPass
//
//  Muss zu BEIDEN Targets gehören (App + Widget-Extension).
//  Die App-Group-ID unten muss exakt mit den Capabilities übereinstimmen.
//

import Foundation

enum WidgetBridge {
    static let suite = "group.lemmidevpixelcraft.freizeitpass"

    static func update(totalSaved: Double, ticketPrice: Double,
                       visitCount: Int = 0, lastVisitName: String? = nil,
                       seasonEnd: Date? = nil) {
        guard let d = UserDefaults(suiteName: suite) else {
            print("⚠️ WidgetBridge: App Group '\(suite)' nicht erreichbar – ID/Capability prüfen!")
            return
        }
        d.set(totalSaved, forKey: "totalSaved")
        d.set(ticketPrice, forKey: "ticketPrice")
        d.set(visitCount, forKey: "visitCount")
        d.set(lastVisitName ?? "", forKey: "lastVisitName")
        if let seasonEnd { d.set(seasonEnd.timeIntervalSince1970, forKey: "seasonEnd") }
    }

    struct Snapshot {
        var totalSaved: Double
        var ticketPrice: Double
        var visitCount: Int
        var lastVisitName: String
        var seasonEnd: Date?
    }

    static func read() -> Snapshot {
        let d = UserDefaults(suiteName: suite)
        let price = d?.double(forKey: "ticketPrice") ?? 727
        let se = d?.double(forKey: "seasonEnd") ?? 0
        return Snapshot(
            totalSaved: d?.double(forKey: "totalSaved") ?? 0,
            ticketPrice: price == 0 ? 727 : price,
            visitCount: d?.integer(forKey: "visitCount") ?? 0,
            lastVisitName: d?.string(forKey: "lastVisitName") ?? "",
            seasonEnd: se == 0 ? nil : Date(timeIntervalSince1970: se))
    }
}
