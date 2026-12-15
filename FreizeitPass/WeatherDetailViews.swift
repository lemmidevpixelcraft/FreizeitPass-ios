//
//  WeatherDetailViews.swift
//  FreizeitPass
//
//  Ausführlichere Wetteranzeige (Symbol, Beschreibung, Temperatur, Niederschlag)
//  und ein wiederverwendbarer Knopf zum Aktualisieren des Standorts.
//

import SwiftUI

// MARK: - Ausführliche Wetteranzeige

/// Zeigt Wetter mit Beschreibung und – falls vorhanden – Niederschlag.
/// Für erfasste Besuche und Ausflüge, wo mehr Platz ist als in einer Zeile.
struct WeatherDetailView: View {
    @Environment(\.theme) var theme
    let code: Int
    let tempMax: Double?
    let tempMin: Double?
    var precipitation: Double? = nil
    /// Kompakt = einzeilig, sonst zweizeilig mit Beschreibung darunter.
    var compact: Bool = false

    private var label: String { WeatherGlyph.label(for: code) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            weatherContent
            WeatherSourcesView()
        }
    }

    @ViewBuilder private var weatherContent: some View {
        if compact {
            HStack(spacing: 6) {
                icon
                temps
                if let p = precipitation, p > 0 {
                    HStack(spacing: 2) {
                        Image(systemName: "drop.fill").font(.system(size: 9))
                        Text(String(format: "%.1f mm", p))
                    }
                    .foregroundStyle(.blue)
                }
            }
            .font(.caption)
        } else {
            HStack(spacing: 10) {
                icon.font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        temps.font(.subheadline.weight(.medium))
                        if !label.isEmpty {
                            Text(label).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    if let p = precipitation, p > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "drop.fill").font(.system(size: 9))
                            Text(String(format: NSLocalizedString("weather_precip %@", comment: ""),
                                        String(format: "%.1f", p)))
                        }
                        .font(.caption2).foregroundStyle(.blue)
                    }
                }
            }
        }
    }

    private var icon: some View {
        Image(systemName: WeatherGlyph.symbol(for: code))
            .foregroundStyle(WeatherGlyph.color(for: code))
            .symbolRenderingMode(.multicolor)
    }

    @ViewBuilder
    private var temps: some View {
        if let tmax = tempMax, let tmin = tempMin {
            Text("\(Int(tmax.rounded()))° / \(Int(tmin.rounded()))°")
        } else if let tmax = tempMax {
            Text("\(Int(tmax.rounded()))°")
        } else if !label.isEmpty {
            Text(label)
        }
    }
}

// MARK: - Standort aktualisieren

/// Kleiner, überall verwendbarer Knopf zum Neuladen des Standorts.
/// Zeigt den Ortsnamen, dreht sich während der Aktualisierung und weist
/// darauf hin, wenn die Freigabe fehlt.
struct LocationRefreshButton: View {
    @Environment(\.theme) var theme
    @EnvironmentObject var location: LocationManager
    /// true = nur Symbol (für enge Leisten), false = mit Ortsnamen
    var iconOnly: Bool = false

    var body: some View {
        Button {
            location.refresh()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbolName)
                    .font(.caption)
                    .foregroundStyle(location.authorized ? theme.c2 : .secondary)
                    .rotationEffect(.degrees(location.isUpdating ? 360 : 0))
                    .animation(location.isUpdating
                               ? .linear(duration: 1).repeatForever(autoreverses: false)
                               : .default,
                               value: location.isUpdating)
                if !iconOnly {
                    Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .padding(.horizontal, iconOnly ? 8 : 10)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var symbolName: String {
        if location.isUpdating { return "arrow.triangle.2.circlepath" }
        return location.authorized ? "location.fill" : "location.slash"
    }

    private var title: String {
        if location.isUpdating { return NSLocalizedString("location_updating", comment: "") }
        if !location.authorized { return NSLocalizedString("location_enable", comment: "") }
        return location.cityName ?? NSLocalizedString("location_unknown", comment: "")
    }
}
