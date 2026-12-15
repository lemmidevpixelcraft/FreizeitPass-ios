//
//  WeatherViews.swift
//  FreizeitPass
//
//  Wetter-Bausteine + Auto-Loader für Besuche und Ausflugsplanung.
//

import SwiftUI
import SwiftData

// Kleines Wetter-Badge (für Besuchszeilen)
struct WeatherBadge: View {
    let code: Int
    let tempMax: Double?
    let tempMin: Double?
    var compact: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 6) {
            Image(systemName: WeatherGlyph.symbol(for: code))
                .foregroundStyle(WeatherGlyph.color(for: code))
                .symbolRenderingMode(.multicolor)
            if let tmax = tempMax {
                if compact {
                    Text("\(Int(tmax.rounded()))°")
                } else if let tmin = tempMin {
                    Text("\(Int(tmax.rounded()))° / \(Int(tmin.rounded()))°")
                } else {
                    Text("\(Int(tmax.rounded()))°")
                }
            }
        }
        .font(compact ? .caption : .subheadline)
        WeatherSourcesView()
        }
    }
}

// Lädt fehlendes Wetter für einen Besuch nach und speichert es im Model
struct VisitWeatherLoader: ViewModifier {
    @Bindable var visit: Visit
    @Environment(\.modelContext) private var context

    func body(content: Content) -> some View {
        content.task {
            guard !(visit.weatherFetched && visit.hasWeather), let f = visit.facility,
                  f.latitude != 0 || f.longitude != 0 else { return }
            if let w = await WeatherService.fetch(lat: f.latitude, lon: f.longitude, date: visit.date) {
                guard !Task.isCancelled else { return }
                visit.weatherCode = w.weatherCode
                visit.weatherTempMax = w.tempMax
                visit.weatherTempMin = w.tempMin
                visit.weatherPrecip = w.precipitationMm
                visit.weatherFetched = true
                try? context.save()
            }
            // Failed/cancelled requests stay retryable on the next appearance.
        }
    }
}

extension View {
    func loadsWeather(for visit: Visit) -> some View {
        modifier(VisitWeatherLoader(visit: visit))
    }
}

// Wetter-Karte für die Ausflugsplanung (Vorhersage)
struct TripWeatherCard: View {
    @EnvironmentObject var settings: AppSettings
    let facility: Facility
    let date: Date
    @State private var weather: DayWeather?
    @State private var loading = true
    @State private var showPaywall = false

    /// Kostenlos sind heute + 2 Tage (also 3 Tage). Alles weiter voraus ist Pro.
    private var freeDayLimit: Int { 3 }
    private var daysAhead: Int {
        let cal = Calendar.current
        return cal.dateComponents([.day],
                                  from: cal.startOfDay(for: Date()),
                                  to: cal.startOfDay(for: date)).day ?? 0
    }
    private var isLocked: Bool { !settings.isPro && daysAhead >= freeDayLimit }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "trip_weather_title", color: Palette.teal)

            if isLocked {
                lockedForecast
            } else if loading {
                HStack { ProgressView(); Text("loading").foregroundStyle(.secondary) }
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if let w = weather {
                HStack(spacing: 16) {
                    Image(systemName: WeatherGlyph.symbol(for: w.weatherCode))
                        .font(.system(size: 44))
                        .symbolRenderingMode(.multicolor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(Int(w.tempMax.rounded()))° / \(Int(w.tempMin.rounded()))°")
                            .font(.title2.bold())
                        Text(WeatherGlyph.label(for: w.weatherCode))
                            .foregroundStyle(.secondary)
                        if w.precipitationMm > 0 {
                            Label(String(format: "%.1f mm", w.precipitationMm), systemImage: "drop.fill")
                                .font(.caption).foregroundStyle(Palette.blue)
                        }
                    }
                    Spacer()
                }
                // einfache Eignungs-Einschätzung
                suitabilityHint(for: w, category: facility.category)
                WeatherSourcesView()
            } else {
                Text("trip_weather_unavailable").foregroundStyle(.secondary)
            }
        }
        .padding()
        .glassCard()
        .sheet(isPresented: $showPaywall) { PaywallView(highlighted: .forecast) }
        .task(id: date) {
            // Gesperrte Tage gar nicht erst abrufen
            guard !isLocked else { loading = false; return }
            loading = true
            weather = await WeatherService.fetch(lat: facility.latitude, lon: facility.longitude, date: date)
            loading = false
        }
    }

    // Ab dem 4. Tag ohne Pro: Vorschau statt Werte
    private var lockedForecast: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Image(systemName: "cloud.sun.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(.secondary)
                    .opacity(0.6)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Image(systemName: "lock.fill").font(.caption)
                        Text("trip_weather_locked_title").font(.subheadline.weight(.semibold))
                    }
                    Text("trip_weather_locked_hint")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
            Button {
                showPaywall = true
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "crown.fill").font(.caption)
                    Text("trip_unlock_pro").font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 18).padding(.vertical, 9)
                .background(Gradients.hero, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func suitabilityHint(for w: DayWeather, category: Category) -> some View {
        let good = isGoodWeather(w, category: category)
        Label(good ? "trip_good_conditions" : "trip_check_conditions",
              systemImage: good ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(good ? Palette.green : Palette.orange)
            .padding(.top, 4)
    }

    private func isGoodWeather(_ w: DayWeather, category: Category) -> Bool {
        switch category {
        case .schwimmbad:
            return w.tempMax >= 22 && w.precipitationMm < 2 && w.weatherCode <= 3
        case .bergbahn:
            return w.precipitationMm < 5 && w.weatherCode < 71
        case .eislaufen:
            return w.tempMax <= 5
        default:
            return w.precipitationMm < 8
        }
    }
}
