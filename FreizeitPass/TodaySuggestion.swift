//
//  TodaySuggestion.swift
//  FreizeitPass
//
//  „Was mache ich heute?" – Karte auf der Übersicht.
//  Nimmt das heutige Wetter am Standort (oder in Innsbruck) und schlägt dazu
//  passende Einrichtungen vor: bei Regen drinnen, bei Sonne draußen.
//

import SwiftUI
import SwiftData
internal import _LocationEssentials

struct TodaySuggestionCard: View {
    @Environment(\.theme) var theme
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var location: LocationManager
    @Query private var facilities: [Facility]

    @State private var today: DayOutlook?
    @State private var loading = false
    @State private var loaded = false
    @State private var showPaywall = false

    // Fallback: Innsbruck, falls kein Standort freigegeben ist
    private var lat: Double { location.current?.coordinate.latitude ?? 47.2692 }
    private var lon: Double { location.current?.coordinate.longitude ?? 11.4041 }

    // Bevorzugte Art je nach Wetter
    private var preferredKind: FacilityKind? {
        guard let o = today else { return nil }
        let rating = ForecastAdvisor.rate(o, for: .outdoor)
        return rating.score == 2 ? .outdoor : (rating.score == 0 ? .indoor : nil)
    }

    // Passende Vorschläge: nach Wetter gefiltert, dann nach Entfernung
    private var suggestions: [Facility] {
        let usable = facilities.filter {
            $0.hasCoordinates && $0.matches(filter: settings.seasonFilter) && !$0.hasReachedLimit
                && $0.isSuitableForSuggestion(on: Date(), maxTemperature: today.map {
                    $0.hasHourly ? $0.daytimeMaxTemp : $0.weather.tempMax
                })
        }
        let matching: [Facility]
        if let kind = preferredKind {
            let hits = usable.filter { $0.kind == kind }
            matching = hits.isEmpty ? usable : hits
        } else {
            matching = usable
        }
        // Nächstgelegene zuerst (falls Standort bekannt)
        return Array(matching.sorted { a, b in
            let da = location.distanceKm(to: a.latitude, a.longitude) ?? .greatestFiniteMagnitude
            let db = location.distanceKm(to: b.latitude, b.longitude) ?? .greatestFiniteMagnitude
            return da == db ? a.name.localizedStandardCompare(b.name) == .orderedAscending : da < db
        }.prefix(3))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.subheadline).foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(theme.heroRich, in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 1) {
                    Text("today_title").font(.subheadline.weight(.semibold))
                    if let w = today {
                        HStack(spacing: 5) {
                            Image(systemName: WeatherGlyph.symbol(for: w.weather.weatherCode))
                                .foregroundStyle(WeatherGlyph.color(for: w.weather.weatherCode))
                            Text("\(Int(w.weather.tempMax))° / \(Int(w.weather.tempMin))°")
                            if let city = location.cityName { Text("· \(city)") }
                        }
                        .font(.caption2).foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    } else if loading {
                        Text("forecast_loading").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                LocationRefreshButton(iconOnly: true)
            }

            if today != nil {
                Text(headline).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Text("suggestions_season_hint").font(.caption2).foregroundStyle(.secondary)
                if suggestions.isEmpty {
                    Text("suggestions_empty").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(suggestions) { f in
                    NavigationLink { FacilityDetailView(facility: f) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: f.category.symbol)
                                .font(.caption)
                                .foregroundStyle(CategoryColor.color(f.categoryRaw, theme: theme))
                                .frame(width: 22)
                            Text(f.name)
                                .font(.subheadline)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .foregroundStyle(.primary)
                                // Nimmt den verfügbaren Platz und kürzt selbst,
                                // statt die Zeile zu verbreitern.
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if let km = location.distanceKm(to: f.latitude, f.longitude) {
                                Text(LocationManager.formatKm(km))
                                    .font(.caption2).foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 7).padding(.horizontal, 10)
                        .background(theme.c1.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                        .contentShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }

                WeatherSourcesView()

                // Mehr Vorschläge (Pro): Tagestipp mit Stundenvorhersage
                if settings.isPro {
                    NavigationLink { DayTipView() } label: { moreLabel }
                        .buttonStyle(.plain)
                } else {
                    Button { showPaywall = true } label: { moreLabel }
                        .buttonStyle(.plain)
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .glassCard(corner: 18)
        .sheet(isPresented: $showPaywall) { PaywallView(highlighted: .forecast) }
        .task { await load() }
        .onChange(of: location.cityName) { _, _ in
            // Neuer Standort -> Wetter und Vorschläge neu bestimmen
            Task { loaded = false; await load() }
        }
    }

    private var moreLabel: some View {
        HStack(spacing: 7) {
            Image(systemName: settings.isPro ? "sparkles" : "lock.fill").font(.caption)
            Text("today_more").font(.caption.weight(.semibold))
            Spacer()
            Image(systemName: "chevron.right").font(.caption2)
        }
        .foregroundStyle(settings.isPro ? theme.c2 : .secondary)
        .padding(.vertical, 9).padding(.horizontal, 10)
        .background(theme.c1.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
        .contentShape(RoundedRectangle(cornerRadius: 10))
    }

    private var headline: String {
        guard let w = today else { return "" }
        switch preferredKind {
        case .outdoor: return NSLocalizedString("today_outdoor", comment: "")
        case .indoor: return NSLocalizedString("today_indoor", comment: "")
        default:
            return (w.hasHourly ? w.daytimeMaxTemp : w.weather.tempMax) >= 15
                ? NSLocalizedString("today_mixed_warm", comment: "")
                : NSLocalizedString("today_mixed_cool", comment: "")
        }
    }

    private func load() async {
        guard !loaded else { return }
        loading = true
        let result = await WeatherService.fetchOutlook(lat: lat, lon: lon, days: 1)
        await MainActor.run {
            today = result.first
            loading = false
            loaded = true
        }
    }
}
