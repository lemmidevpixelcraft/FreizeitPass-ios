//
//  Forecast.swift
//  FreizeitPass
//
//  Created by Simon Außerlechner on 19.06.26.
//


import Foundation

struct Forecast {
    let totalSaved: Double
    let ticketPrice: Double
    let seasonStart: Date
    let visitDates: [Date]

    private var cal: Calendar { .current }
    private let now = Date()

    var isPaidOff: Bool { totalSaved >= ticketPrice }
    var remaining: Double { max(0, ticketPrice - totalSaved) }

    // Saisonende = Saisonstart + 1 Jahr (1.10. -> 30.9.)
    var seasonEnd: Date {
        cal.date(byAdding: .year, value: 1, to: seasonStart)
            .flatMap { cal.date(byAdding: .day, value: -1, to: $0) } ?? seasonStart
    }

    // Wie viele Tage läuft die Saison schon (mind. 1, um Division durch 0 zu vermeiden)
    private var daysActive: Int {
        let start = max(seasonStart, visitDates.min() ?? seasonStart)
        let days = cal.dateComponents([.day], from: start, to: now).day ?? 0
        return max(1, days)
    }

    // Durchschnittliche Ersparnis pro Tag
    var savingsPerDay: Double {
        guard !visitDates.isEmpty else { return 0 }
        return totalSaved / Double(daysActive)
    }

    // Prognostiziertes Break-even-Datum (nil = noch keine Daten / unerreichbar)
    var breakEvenDate: Date? {
        if isPaidOff { return visitDates.max() }      // schon erreicht
        guard savingsPerDay > 0 else { return nil }   // keine Tendenz berechenbar
        let daysNeeded = remaining / savingsPerDay
        return cal.date(byAdding: .day, value: Int(daysNeeded.rounded(.up)), to: now)
    }

    // Schaffst du es vor Saisonende?
    var reachesBeforeSeasonEnd: Bool {
        guard let be = breakEvenDate else { return false }
        return be <= seasonEnd
    }

    // Menschlich lesbarer Satz fürs Dashboard
    var summaryText: String {
        if isPaidOff {
            let profit = totalSaved - ticketPrice
            return profit > 0
                ? "Ticket bezahlt – schon €\(Int(profit)) im Plus! 🎉"
                : "Ticket genau bezahlt! 🎉"
        }
        guard let be = breakEvenDate else {
            return "Trag ein paar Besuche ein, dann prognostiziere ich dein Break-even-Datum."
        }
        let df = DateFormatter()
        df.locale = Locale(identifier: "de_AT")
        df.dateStyle = .medium
        if reachesBeforeSeasonEnd {
            return "Bei deinem Tempo ist das Ticket am \(df.string(from: be)) bezahlt."
        } else {
            return "Bei aktuellem Tempo erreichst du den Ticketpreis nicht vor Saisonende (\(df.string(from: seasonEnd)))."
        }
    }
}