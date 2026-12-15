//
//  FacilityForecast.swift
//  FreizeitPass
//
//  Mehrtages-Wettervorschau je Einrichtung mit passender Empfehlung:
//  Bei Indoor-Zielen ist Regen ein Pluspunkt, bei Outdoor-Zielen Sonne.
//
//  Kostenlos: 3 Tage. Pro: 10 Tage.
//

import SwiftUI
import SwiftData

// MARK: - Indoor / Outdoor

enum FacilityKind {
    case indoor, outdoor, mixed

    var icon: String {
        switch self {
        case .indoor: return "house.fill"
        case .outdoor: return "sun.max.fill"
        case .mixed: return "square.split.2x1.fill"
        }
    }
}

extension Facility {
    /// Schätzt aus Kategorie und Name, ob die Einrichtung drinnen oder draußen ist.
    var kind: FacilityKind {
        let n = name.lowercased()

        // Eindeutige Hinweise im Namen haben Vorrang
        let indoorWords = ["hallenbad", "eishalle", "halle", "museum", "therme", "dome", "kristallwelten"]
        let outdoorWords = ["freibad", "badesee", "freischwimmbad", "strand", "see", "badeanlage",
                            "eislaufplatz", "eisplatz", "freiluft"]
        if indoorWords.contains(where: { n.contains($0) }) { return .indoor }
        if outdoorWords.contains(where: { n.contains($0) }) { return .outdoor }

        // Sonst nach Kategorie
        switch category {
        case .museum: return .indoor
        case .bergbahn: return .outdoor
        case .schwimmbad: return .mixed     // Hallen- und Freibäder gemischt
        case .eislaufen: return .mixed
        default: return .mixed
        }
    }
}

// MARK: - Bewertung eines Tages

struct DayRating {
    let score: Int          // 0 = ungünstig, 1 = ok, 2 = gut
    let textKey: String     // Empfehlungstext
    var color: Color {
        switch score {
        case 2: return .green
        case 1: return .orange
        default: return .secondary
        }
    }
}

enum ForecastAdvisor {

    /// Bewertet einen Tag für eine Einrichtung – auf Basis der Stunden im
    /// Tagesfenster (9–18 Uhr), nicht der 24-Stunden-Summe.
    static func rate(_ outlook: DayOutlook, for kind: FacilityKind) -> DayRating {
        let wetShare = outlook.daytimeWetShare
        let maxTemp = outlook.hasHourly ? outlook.daytimeMaxTemp : outlook.weather.tempMax

        // Einordnung des Tages
        let mostlyWet = wetShare >= 0.5          // überwiegend nass tagsüber
        let someRain  = wetShare >= 0.2          // zeitweise nass
        let dryDay    = wetShare < 0.2
        let clear     = WeatherCodes.isClear(outlook.weather.weatherCode)
        let warm      = maxTemp >= 18

        switch kind {
        case .indoor:
            if mostlyWet { return DayRating(score: 2, textKey: "advice_indoor_rain") }
            if dryDay && clear && warm { return DayRating(score: 1, textKey: "advice_indoor_sunny") }
            return DayRating(score: 1, textKey: "advice_indoor_ok")

        case .outdoor:
            if dryDay && warm { return DayRating(score: 2, textKey: "advice_outdoor_sunny") }
            if mostlyWet { return DayRating(score: 0, textKey: "advice_outdoor_rain") }
            if someRain { return DayRating(score: 1, textKey: "advice_outdoor_showers") }
            return DayRating(score: 1, textKey: "advice_outdoor_ok")

        case .mixed:
            if dryDay && warm { return DayRating(score: 2, textKey: "advice_mixed_sunny") }
            if mostlyWet { return DayRating(score: 1, textKey: "advice_mixed_rain") }
            return DayRating(score: 1, textKey: "advice_mixed_ok")
        }
    }
}

// MARK: - Vorschau-Abschnitt

struct FacilityForecastSection: View {
    @Environment(\.theme) var theme
    @EnvironmentObject var settings: AppSettings
    let facility: Facility

    @State private var days: [DayOutlook] = []
    @State private var loading = false
    @State private var loadFailed = false
    @State private var showPaywall = false

    private var freeDays: Int { 3 }
    private var proDays: Int { 10 }
    private var shownDays: Int { settings.isPro ? proDays : freeDays }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "forecast_section", color: theme.c2)

            // Hinweis zur Einrichtungsart
            HStack(spacing: 6) {
                Image(systemName: facility.kind.icon).font(.caption2)
                Text(kindLabel).font(.caption)
            }
            .foregroundStyle(.secondary)

            if loading {
                HStack { ProgressView(); Text("forecast_loading").font(.caption).foregroundStyle(.secondary) }
                    .frame(maxWidth: .infinity, alignment: .center).padding(.vertical, 12)
            } else if loadFailed || days.isEmpty {
                Text("forecast_unavailable").font(.caption).foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                // Tagesstreifen
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(days.prefix(shownDays)) { item in
                            dayTile(item)
                        }
                        if !settings.isPro { lockedTile }
                    }
                    .padding(.horizontal, 2)
                }

                // Empfehlung für den besten Tag
                if let best = bestDay {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "lightbulb.fill")
                            .font(.caption).foregroundStyle(.yellow)
                        Text(bestDayText(best))
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.c1.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                }
                WeatherSourcesView()
            }
        }
        .task { await load() }
        .sheet(isPresented: $showPaywall) { PaywallView(highlighted: .forecast) }
    }

    private var kindLabel: LocalizedStringKey {
        switch facility.kind {
        case .indoor: return "kind_indoor"
        case .outdoor: return "kind_outdoor"
        case .mixed: return "kind_mixed"
        }
    }

    // Einzelner Tag
    private func dayTile(_ outlook: DayOutlook) -> some View {
        let date = outlook.date
        let w = outlook.weather
        let rating = ForecastAdvisor.rate(outlook, for: facility.kind)
        return VStack(spacing: 5) {
            Text(date, format: .dateTime.weekday(.abbreviated))
                .font(.caption2.weight(.medium)).foregroundStyle(.secondary)
            Image(systemName: WeatherGlyph.symbol(for: w.weatherCode))
                .font(.title3)
                .foregroundStyle(WeatherGlyph.color(for: w.weatherCode))
                .frame(height: 24)
            Text("\(Int(w.tempMax))°").font(.subheadline.weight(.semibold))
            Text("\(Int(w.tempMin))°").font(.caption2).foregroundStyle(.secondary)
            Circle().fill(rating.color).frame(width: 6, height: 6)
        }
        .frame(width: 58)
        .padding(.vertical, 10)
        .background(theme.c1.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
    }

    // Gesperrte Kachel als Hinweis auf Pro
    private var lockedTile: some View {
        Button { showPaywall = true } label: {
            VStack(spacing: 6) {
                Image(systemName: "lock.fill").font(.subheadline).foregroundStyle(.secondary)
                Text("forecast_more_days").font(.caption2).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(width: 78)
            .padding(.vertical, 10)
            .background(theme.c1.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.secondary.opacity(0.25),
                                  style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            )
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    // Bester Tag im sichtbaren Zeitraum
    private var bestDay: DayOutlook? {
        days.prefix(shownDays).max { a, b in
            ForecastAdvisor.rate(a, for: facility.kind).score
                < ForecastAdvisor.rate(b, for: facility.kind).score
        }
    }

    private func bestDayText(_ item: DayOutlook) -> String {
        let rating = ForecastAdvisor.rate(item, for: facility.kind)
        let fmt = DateFormatter()
        fmt.locale = Locale.current
        fmt.setLocalizedDateFormatFromTemplate("EEEE")
        let day = Calendar.current.isDateInToday(item.date)
            ? NSLocalizedString("today", comment: "")
            : fmt.string(from: item.date)
        return String(format: NSLocalizedString(rating.textKey, comment: ""), day)
    }

    private func load() async {
        guard days.isEmpty, facility.hasCoordinates else { return }
        loading = true
        let result = await WeatherService.fetchOutlook(
            lat: facility.latitude, lon: facility.longitude, days: proDays)
        await MainActor.run {
            days = result
            loadFailed = result.isEmpty
            loading = false
        }
    }
}
