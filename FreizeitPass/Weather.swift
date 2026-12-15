//
//  Weather.swift
//  FreizeitPass
//
//  Wetterdaten ausschließlich über Apple Weather / WeatherKit.
//  - Historisch: Wetter zu vergangenen Besuchen
//  - Vorhersage: bis zu 10 Kalendertage einschließlich heute
//

import Foundation

nonisolated struct DayWeather: Codable, Equatable, Sendable {
    var weatherCode: Int
    var tempMax: Double
    var tempMin: Double
    var precipitationMm: Double
    var sunshineHours: Double?
}

/// Eine Stunde der Vorhersage.
nonisolated struct HourWeather: Identifiable, Equatable, Sendable {
    var id: Date { date }
    let date: Date
    let weatherCode: Int
    let temp: Double
    let precipitationMm: Double

    var isWet: Bool {
        precipitationMm >= 0.2 || WeatherCodes.isWet(weatherCode)
    }
}

/// Ein Tag mit Tageswerten UND Stundenwerten.
nonisolated struct DayOutlook: Identifiable, Equatable, Sendable {
    var id: Date { date }
    let date: Date
    let weather: DayWeather
    let hours: [HourWeather]

    /// Relevantes Tagesfenster (Unternehmungen finden zwischen 9 und 18 Uhr statt).
    static let dayStartHour = 9
    static let dayEndHour = 18

    var daytimeHours: [HourWeather] {
        let cal = WeatherService.calendar
        return hours.filter {
            let h = cal.component(.hour, from: $0.date)
            return h >= Self.dayStartHour && h <= Self.dayEndHour
        }
    }

    /// Niederschlag nur im Tagesfenster (statt über 24 Stunden).
    var daytimePrecipitation: Double {
        daytimeHours.reduce(0) { $0 + $1.precipitationMm }
    }

    /// Anteil nasser Stunden im Tagesfenster (0…1).
    var daytimeWetShare: Double {
        let list = daytimeHours
        guard !list.isEmpty else { return weather.precipitationMm >= 2 ? 1 : 0 }
        return Double(list.filter { $0.isWet }.count) / Double(list.count)
    }

    /// Längstes zusammenhängendes trockenes Zeitfenster tagsüber.
    var driestWindow: (start: Date, end: Date)? {
        let list = daytimeHours.sorted { $0.date < $1.date }
        var best: (Date, Date)?
        var runStart: Date?
        var last: Date?
        var bestLength = 0
        var length = 0
        for h in list {
            if let last, h.date.timeIntervalSince(last) > 3601 {
                runStart = nil; length = 0
            }
            if !h.isWet {
                if runStart == nil { runStart = h.date; length = 0 }
                length += 1
                last = h.date
                if length > bestLength, let s = runStart, let e = last {
                    bestLength = length; best = (s, e)
                }
            } else {
                runStart = nil; length = 0
            }
        }
        guard let b = best, bestLength >= 2 else { return nil }
        return (b.0, b.1)
    }

    /// Wärmster Wert im Tagesfenster (aussagekräftiger als das 24h-Maximum).
    var daytimeMaxTemp: Double {
        daytimeHours.map(\.temp).max() ?? weather.tempMax
    }

    /// Stunden ohne Stundendaten? Dann auf Tageswerte zurückfallen.
    var hasHourly: Bool { !daytimeHours.isEmpty }
}

/// Gemeinsame Einordnung der intern verwendeten WMO-Wettercodes.
nonisolated enum WeatherCodes {
    static func isWet(_ code: Int) -> Bool {
        (51...67).contains(code) || (71...77).contains(code)
            || (80...82).contains(code) || (95...99).contains(code)
    }
    static func isClear(_ code: Int) -> Bool { code <= 2 }
}

@MainActor
enum WeatherService {
    nonisolated static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Vienna")!
        return calendar
    }

    static func fetch(lat: Double, lon: Double, date: Date) async -> DayWeather? {
        guard validCoordinate(lat, lon), !Task.isCancelled else { return nil }
        let value = await AppleWeatherProvider.shared.fetch(lat: lat, lon: lon, date: date)
        return Task.isCancelled ? nil : value
    }

    static func fetchRange(lat: Double, lon: Double, days: Int) async -> [(date: Date, weather: DayWeather)] {
        let result = await fetchOutlook(lat: lat, lon: lon, days: days)
        return result.map { ($0.date, $0.weather) }
    }

    static func fetchOutlook(lat: Double, lon: Double, days: Int) async -> [DayOutlook] {
        guard validCoordinate(lat, lon), days > 0, !Task.isCancelled else { return [] }
        let result = await AppleWeatherProvider.shared.outlook(lat: lat, lon: lon, days: min(10, days))
        return Task.isCancelled ? [] : result
    }

    private static func validCoordinate(_ lat: Double, _ lon: Double) -> Bool {
        lat.isFinite && lon.isFinite && (-90...90).contains(lat) && (-180...180).contains(lon)
    }
}
