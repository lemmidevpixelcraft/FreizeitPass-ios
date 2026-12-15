//
//  DayTipView.swift
//  FreizeitPass
//
//  Created by Simon Außerlechner on 31.08.26.
//


//
//  DayTipView.swift
//  FreizeitPass
//
//  Tagestipp (Pro): stundenweise Vorhersage plus passende Vorschläge –
//  wann es trocken ist, wofür sich der Tag eignet und welche Ziele passen.
//

import SwiftUI
import SwiftData
internal import _LocationEssentials

struct DayTipView: View {
    @Environment(\.theme) var theme
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var location: LocationManager
    @Query private var facilities: [Facility]

    @State private var outlook: DayOutlook?
    @State private var loading = false
    @State private var loaded = false

    private var lat: Double { location.current?.coordinate.latitude ?? 47.2692 }
    private var lon: Double { location.current?.coordinate.longitude ?? 11.4041 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if loading {
                    HStack { ProgressView(); Text("forecast_loading").font(.caption).foregroundStyle(.secondary) }
                        .frame(maxWidth: .infinity).padding(.top, 40)
                } else if let o = outlook {
                    summaryCard(o)
                    hourlyStrip(o)
                    windowCard(o)
                    suggestionsSection(o)
                    WeatherSourcesView()
                } else {
                    Text("forecast_unavailable").font(.callout).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity).padding(.top, 40)
                }
            }
            .padding()
        }
        .navigationTitle("daytip_title")
        .navigationBarTitleDisplayMode(.inline)
        .background(AppBackground())
        .task { await load() }
    }

    // Kopf: Wetter und Einordnung des Tages
    private func summaryCard(_ o: DayOutlook) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Image(systemName: WeatherGlyph.symbol(for: o.weather.weatherCode))
                    .font(.system(size: 40))
                    .foregroundStyle(WeatherGlyph.color(for: o.weather.weatherCode))
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Int(o.weather.tempMax))° / \(Int(o.weather.tempMin))°")
                        .font(.title2.bold())
                    if let city = location.cityName {
                        Text(city).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
            Text(dayVerdict(o)).font(.subheadline).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding().glassCard(corner: 18)
    }

    // Stundenweise Vorhersage
    private func hourlyStrip(_ o: DayOutlook) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "daytip_hourly", color: theme.c2)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(relevantHours(o)) { h in
                        VStack(spacing: 5) {
                            Text(h.date, format: .dateTime.hour())
                                .font(.caption2).foregroundStyle(.secondary)
                            Image(systemName: WeatherGlyph.symbol(for: h.weatherCode))
                                .font(.subheadline)
                                .foregroundStyle(WeatherGlyph.color(for: h.weatherCode))
                                .frame(height: 20)
                            Text("\(Int(h.temp))°").font(.caption.weight(.semibold))
                            if h.precipitationMm > 0 {
                                Text(String(format: "%.1f", h.precipitationMm))
                                    .font(.system(size: 9)).foregroundStyle(.blue)
                            } else {
                                Text(" ").font(.system(size: 9))
                            }
                        }
                        .frame(width: 48)
                        .padding(.vertical, 8)
                        .background(h.isWet ? Color.blue.opacity(0.10) : theme.c1.opacity(0.07),
                                    in: RoundedRectangle(cornerRadius: 10))
                    }
                }
                .padding(.horizontal, 2)
            }
        }
    }

    // Bestes trockenes Zeitfenster
    @ViewBuilder
    private func windowCard(_ o: DayOutlook) -> some View {
        if let w = o.driestWindow {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "sun.max.fill").foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("daytip_best_window").font(.subheadline.weight(.semibold))
                    Text(String(format: NSLocalizedString("daytip_window_range %@ %@", comment: ""),
                                timeString(w.start), timeString(w.end)))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding().glassCard(corner: 16)
        }
    }

    // Aktivitäts-Vorschläge nach Wetterlage
    private func suggestionsSection(_ o: DayOutlook) -> some View {
        let kind = recommendedKind(o)
        let eligible = facilities.filter {
            $0.hasCoordinates && $0.matches(filter: settings.seasonFilter)
                && !$0.hasReachedLimit
                && $0.isSuitableForSuggestion(on: o.date,
                    maxTemperature: o.hasHourly ? o.daytimeMaxTemp : o.weather.tempMax)
        }
        let preferred = eligible.filter { kind == nil || $0.kind == kind }
        let list = (preferred.isEmpty ? eligible : preferred).sorted {
            (location.distanceKm(to: $0.latitude, $0.longitude) ?? .greatestFiniteMagnitude)
                < (location.distanceKm(to: $1.latitude, $1.longitude) ?? .greatestFiniteMagnitude)
        }.prefix(6)

        return VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "daytip_suggestions", color: theme.c2)
            Text(activityHint(o)).font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("suggestions_season_hint").font(.caption2).foregroundStyle(.secondary)
            if list.isEmpty { Text("suggestions_empty").font(.caption).foregroundStyle(.secondary) }
            ForEach(Array(list)) { f in
                NavigationLink { FacilityDetailView(facility: f) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: f.category.symbol).font(.caption)
                            .foregroundStyle(CategoryColor.color(f.categoryRaw, theme: theme))
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(f.name).font(.subheadline).lineLimit(1).foregroundStyle(.primary)
                            Text(kindLabel(f.kind)).font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 6)
                        if let km = location.distanceKm(to: f.latitude, f.longitude) {
                            Text(LocationManager.formatKm(km)).font(.caption2)
                                .foregroundStyle(.secondary).fixedSize()
                        }
                        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 8).padding(.horizontal, 10)
                    .background(theme.c1.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                    .contentShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Logik

    private func relevantHours(_ o: DayOutlook) -> [HourWeather] {
        let now = Date()
        let upcoming = o.hours.filter { $0.date >= now.addingTimeInterval(-3600) }
        return Array((upcoming.isEmpty ? o.hours : upcoming).prefix(14))
    }

    private func recommendedKind(_ o: DayOutlook) -> FacilityKind? {
        let wet = o.daytimeWetShare
        if wet >= 0.5 { return .indoor }
        if wet < 0.2 && (o.hasHourly ? o.daytimeMaxTemp : o.weather.tempMax) >= 15 { return .outdoor }
        return nil
    }

    private func dayVerdict(_ o: DayOutlook) -> String {
        let wet = o.daytimeWetShare
        if wet >= 0.5 { return NSLocalizedString("daytip_verdict_wet", comment: "") }
        if wet >= 0.2 { return NSLocalizedString("daytip_verdict_mixed", comment: "") }
        return NSLocalizedString("daytip_verdict_dry", comment: "")
    }

    private func activityHint(_ o: DayOutlook) -> String {
        switch recommendedKind(o) {
        case .outdoor: return NSLocalizedString("daytip_hint_outdoor", comment: "")
        case .indoor:  return NSLocalizedString("daytip_hint_indoor", comment: "")
        default:       return NSLocalizedString("daytip_hint_mixed", comment: "")
        }
    }

    private func kindLabel(_ k: FacilityKind) -> LocalizedStringKey {
        switch k {
        case .indoor: return "kind_indoor"
        case .outdoor: return "kind_outdoor"
        case .mixed: return "kind_mixed"
        }
    }

    private func timeString(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale.current
        f.setLocalizedDateFormatFromTemplate("HH")
        return f.string(from: d)
    }

    private func load() async {
        guard !loaded else { return }
        loading = true
        let result = await WeatherService.fetchOutlook(lat: lat, lon: lon, days: 1)
        await MainActor.run {
            outlook = result.first
            loading = false
            loaded = true
        }
    }
}
