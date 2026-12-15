import Foundation
internal import CoreLocation
import WeatherKit

/// Shared short-lived cache and request coalescing for the sole weather provider.
/// No current-weather substitution for a missing historical/future date.
actor AppleWeatherProvider {
    static let shared = AppleWeatherProvider()
    private struct Entry {
        let expires: Date
        let days: [DayOutlook]
    }
    private var cache: [String: Entry] = [:]
    private var pending: [String: Task<[DayOutlook], Never>] = [:]

    func fetch(lat: Double, lon: Double, date: Date) async -> DayWeather? {
        let target = WeatherService.calendar.startOfDay(for: date)
        let days = await request(lat: lat, lon: lon, start: target, days: 1, hourly: false)
        return days.first { WeatherService.calendar.isDate($0.date, inSameDayAs: target) }?.weather
    }

    func outlook(lat: Double, lon: Double, days: Int) async -> [DayOutlook] {
        await request(lat: lat, lon: lon,
                      start: WeatherService.calendar.startOfDay(for: Date()),
                      days: min(10, max(1, days)), hourly: true)
    }

    private func request(lat: Double, lon: Double, start: Date,
                         days: Int, hourly: Bool) async -> [DayOutlook] {
        let calendar = WeatherService.calendar
        let today = calendar.startOfDay(for: Date())
        guard let earliest = calendar.date(from: DateComponents(year: 2021, month: 8, day: 1)),
              let limit = calendar.date(byAdding: .day, value: 10, to: today),
              let requestedEnd = calendar.date(byAdding: .day, value: days, to: start),
              start >= earliest, start < limit, !Task.isCancelled else { return [] }
        let end = min(requestedEnd, limit)
        let key = "\(lat)|\(lon)|\(start.timeIntervalSince1970)|\(end.timeIntervalSince1970)|\(hourly)"
        let now = Date()
        cache = cache.filter { $0.value.expires > now }
        if let entry = cache[key] { return entry.days }
        if let task = pending[key] { return await task.value }
        let task = Task { await Self.load(lat: lat, lon: lon, start: start, end: end, hourly: hourly) }
        pending[key] = task
        let result = await task.value
        pending[key] = nil
        if cache.count >= 32, let oldest = cache.min(by: { $0.value.expires < $1.value.expires })?.key {
            cache[oldest] = nil
        }
        // Short negative cache prevents repeated signing/network failures.
        cache[key] = Entry(expires: Date().addingTimeInterval(result.isEmpty ? 60 : 900), days: result)
        return result
    }

    private static func load(lat: Double, lon: Double, start: Date, end: Date,
                             hourly: Bool) async -> [DayOutlook] {
        let service = WeatherKit.WeatherService.shared
        let location = CLLocation(latitude: lat, longitude: lon)
        do {
            let daily: WeatherKit.Forecast<WeatherKit.DayWeather> = try await service.weather(
                for: location, including: .daily(startDate: start, endDate: end))
            // An hourly failure must not discard usable daily weather.
            var hours: [HourWeather] = []
            if hourly, !Task.isCancelled,
               let forecast = try? await service.weather(for: location,
                       including: WeatherQuery<WeatherKit.Forecast<WeatherKit.HourWeather>>.hourly(
                           startDate: start, endDate: end)) {
                hours = forecast.compactMap { hour in
                    let temperature = hour.temperature.converted(to: .celsius).value
                    let rain = hour.precipitationAmount.converted(to: .millimeters).value
                    guard hour.date >= start, hour.date < end,
                          temperature.isFinite, rain.isFinite, rain >= 0 else { return nil }
                    return HourWeather(date: hour.date, weatherCode: code(hour.condition),
                                       temp: temperature, precipitationMm: rain)
                }
            }
            let calendar = WeatherService.calendar
            let byDay = Dictionary(grouping: hours) { calendar.startOfDay(for: $0.date) }
            return daily.compactMap { day in
                let date = calendar.startOfDay(for: day.date)
                let high = day.highTemperature.converted(to: .celsius).value
                let low = day.lowTemperature.converted(to: .celsius).value
                let rain = day.precipitationAmount.converted(to: .millimeters).value
                guard date >= start, date < end, high.isFinite, low.isFinite,
                      high >= low, rain.isFinite, rain >= 0 else { return nil }
                let weather = DayWeather(weatherCode: code(day.condition), tempMax: high,
                                         tempMin: low, precipitationMm: rain,
                                         sunshineHours: nil)
                return DayOutlook(date: date, weather: weather,
                                  hours: (byDay[date] ?? []).sorted { $0.date < $1.date })
            }.sorted { $0.date < $1.date }
        } catch {
            #if DEBUG
            print("[Weather] Apple Weather: \(error.localizedDescription)")
            #endif
            return []
        }
    }

    /// Translate Apple's conditions to the WMO codes used throughout the app.
    private static func code(_ condition: WeatherCondition) -> Int {
        switch condition {
        case .clear, .hot: return 0
        case .mostlyClear: return 1
        case .partlyCloudy: return 2
        case .cloudy, .mostlyCloudy, .breezy, .windy, .frigid: return 3
        case .foggy, .haze, .smoky, .blowingDust: return 45
        case .drizzle: return 53
        case .freezingDrizzle: return 56
        case .rain: return 63
        case .heavyRain: return 65
        case .freezingRain: return 67
        case .sunShowers: return 80
        case .flurries, .sunFlurries: return 71
        case .snow, .blowingSnow: return 73
        case .heavySnow, .blizzard: return 75
        case .sleet, .wintryMix: return 77
        case .isolatedThunderstorms, .scatteredThunderstorms, .thunderstorms: return 95
        case .strongStorms, .hail, .hurricane, .tropicalStorm: return 99
        @unknown default: return 3
        }
    }
}
