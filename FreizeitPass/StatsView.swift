//
//  StatsView.swift
//  FreizeitPass
//

import SwiftUI
import SwiftData
import Charts
internal import _LocationEssentials

struct StatsView: View {
    @Query private var allVisits: [Visit]
    private var visits: [Visit] {
        allVisits.filter { SeasonManager.isInCurrentSeason($0.date, settings: settings) }
    }
    @Query private var facilities: [Facility]
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var location: LocationManager
    @Environment(\.theme) var theme

    private var totalSaved: Double { visits.reduce(0) { $0 + $1.savedAmount } }
    private var avgPerVisit: Double { visits.isEmpty ? 0 : totalSaved / Double(visits.count) }

    private var byCategory: [(category: Category, total: Double)] {
        var map: [Category: Double] = [:]
        for v in visits { if let c = v.facility?.category { map[c, default: 0] += v.savedAmount } }
        return Category.allCases.compactMap { c in
            guard let t = map[c], t > 0 else { return nil }; return (c, t)
        }.sorted { $0.total > $1.total }
    }
    private var byCompanion: [(name: String, total: Double, count: Int)] {
        var totals: [String: Double] = [:]; var counts: [String: Int] = [:]
        for v in visits {
            let n = v.companions.trimmingCharacters(in: .whitespaces); guard !n.isEmpty else { continue }
            totals[n, default: 0] += v.savedAmount; counts[n, default: 0] += 1
        }
        return totals.map { ($0.key, $0.value, counts[$0.key] ?? 0) }.sorted { $0.total > $1.total }
    }
    private var byMonth: [(label: String, total: Double)] {
        let cal = Calendar.current; var map: [Date: Double] = [:]
        for v in visits {
            let comps = cal.dateComponents([.year, .month], from: v.date)
            if let m = cal.date(from: comps) { map[m, default: 0] += v.savedAmount }
        }
        let df = DateFormatter(); df.dateFormat = "MMM yy"
        return map.keys.sorted().map { (df.string(from: $0), map[$0] ?? 0) }
    }
    private var cumulative: [(date: Date, total: Double)] {
        let sorted = visits.sorted { $0.date < $1.date }; var running = 0.0
        return sorted.map { v in running += v.savedAmount; return (v.date, running) }
    }
    private var topFacilities: [(name: String, total: Double, count: Int)] {
        var totals: [String: Double] = [:]; var counts: [String: Int] = [:]
        for v in visits { guard let n = v.facility?.name else { continue }
            totals[n, default: 0] += v.savedAmount; counts[n, default: 0] += 1 }
        return totals.map { ($0.key, $0.value, counts[$0.key] ?? 0) }.sorted { $0.total > $1.total }
    }

    // Nächstgelegene Einrichtungen (basierend auf aktuellem Standort)
    private var nearestFacilities: [(facility: Facility, km: Double)] {
        guard location.current != nil else { return [] }
        return facilities.compactMap { f -> (Facility, Double)? in
            guard let km = location.distanceKm(to: f.latitude, f.longitude) else { return nil }
            return (f, km)
        }
        .sorted { $0.1 < $1.1 }
        .prefix(5)
        .map { ($0.0, $0.1) }
    }

    var body: some View {
        NavigationStack {
            if visits.isEmpty {
                ContentUnavailableView("stats_empty_title", systemImage: "chart.bar",
                                       description: Text("stats_empty_desc"))
                    .background(AppBackground())
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text(String(format: NSLocalizedString("current_ticket_season %@", comment: ""),
                                    SeasonManager.label(for: SeasonManager.currentStart(settings: settings))))
                            .font(.caption).foregroundStyle(.secondary)
                        locationBanner

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                            miniTile("stat_total_visits", "\(visits.count)", "checkmark.seal.fill",
                                     LinearGradient(colors: [Palette.blue, Palette.indigo], startPoint: .topLeading, endPoint: .bottomTrailing))
                            miniTile("stat_avg_per_visit", euro(avgPerVisit), "divide.circle.fill", Gradients.hero)
                        }

                        if cumulative.count > 1 {
                            card("chart_cumulative") {
                                Chart {
                                    ForEach(cumulative, id: \.date) { item in
                                        AreaMark(x: .value("Date", item.date), y: .value("€", item.total))
                                            .foregroundStyle(Palette.teal.opacity(0.18).gradient)
                                        LineMark(x: .value("Date", item.date), y: .value("€", item.total))
                                            .foregroundStyle(Palette.blue).interpolationMethod(.monotone)
                                    }
                                    RuleMark(y: .value("Ticket", settings.ticketPrice))
                                        .foregroundStyle(Palette.orange)
                                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                                        .annotation(position: .top, alignment: .leading) {
                                            Text("ticket_line_label").font(.caption2).foregroundStyle(Palette.orange)
                                        }
                                }.frame(height: 200)
                            }
                        }

                        card("chart_per_month") {
                            Chart(byMonth, id: \.label) { item in
                                BarMark(x: .value("Month", item.label), y: .value("€", item.total))
                                    .foregroundStyle(Gradients.hero).cornerRadius(6)
                            }.frame(height: 200)
                        }

                        if !byCategory.isEmpty {
                            card("chart_per_category") {
                                Chart(byCategory, id: \.category) { item in
                                    SectorMark(angle: .value("€", item.total), innerRadius: .ratio(0.55), angularInset: 2)
                                        .foregroundStyle(by: .value("Category", item.category.rawValue))
                                        .cornerRadius(4)
                                }.frame(height: 220)
                            }
                        }

                        if !topFacilities.isEmpty {
                            card("chart_top_places") {
                                VStack(spacing: 10) {
                                    ForEach(Array(topFacilities.prefix(5).enumerated()), id: \.element.name) { idx, item in
                                        HStack {
                                            ZStack {
                                                Circle().fill(Gradients.hero).frame(width: 26, height: 26)
                                                Text("\(idx + 1)").font(.caption.bold()).foregroundStyle(.white)
                                            }
                                            Text(item.name).lineLimit(1)
                                            Spacer()
                                            Text("\(item.count)×").font(.caption).foregroundStyle(.secondary)
                                            Text(euro(item.total)).foregroundStyle(Palette.green).bold()
                                        }.font(.subheadline)
                                    }
                                }
                            }
                        }

                        if !byCompanion.isEmpty {
                            card("chart_companions") {
                                VStack(spacing: 10) {
                                    ForEach(byCompanion.prefix(8), id: \.name) { item in
                                        HStack {
                                            Image(systemName: "person.fill").foregroundStyle(Palette.indigo)
                                            Text(item.name); Spacer()
                                            Text("\(item.count)×").foregroundStyle(.secondary)
                                            Text(euro(item.total)).foregroundStyle(Palette.green).bold()
                                        }.font(.subheadline)
                                    }
                                }
                            }
                        }
                    }
                    .padding()
                }
                .navigationTitle("nav_stats")
                .background(AppBackground())
            }
        }
        .onAppear { if location.current == nil { location.request() } }
    }

    // Standort-Banner: "Basierend auf aktuellem Standort in ORT" + manuelles Update + Nächste
    @ViewBuilder
    private var locationBanner: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "location.fill").foregroundStyle(Palette.blue)
                VStack(alignment: .leading, spacing: 1) {
                    if let city = location.cityName {
                        Text(String(format: NSLocalizedString("stats_location_based %@", comment: ""), city))
                            .font(.subheadline.weight(.medium))
                    } else if location.authorized {
                        Text("stats_location_locating").font(.subheadline.weight(.medium))
                    } else {
                        Text("stats_location_off").font(.subheadline.weight(.medium))
                    }
                    if let loc = location.current {
                        Text(String(format: NSLocalizedString("stats_location_coords %@ %@", comment: ""),
                                    String(format: "%.3f", loc.coordinate.latitude),
                                    String(format: "%.3f", loc.coordinate.longitude)))
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button {
                    location.refresh()
                } label: {
                    Image(systemName: "arrow.clockwise.circle.fill")
                        .font(.title2).foregroundStyle(Palette.blue)
                        .rotationEffect(.degrees(location.isUpdating ? 360 : 0))
                        .animation(location.isUpdating ?
                            .linear(duration: 1).repeatForever(autoreverses: false) : .default,
                            value: location.isUpdating)
                }
            }

            if !nearestFacilities.isEmpty {
                Divider()
                Text("stats_nearest_title").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(nearestFacilities, id: \.facility.persistentModelID) { item in
                    HStack(spacing: 10) {
                        Image(systemName: item.facility.category.symbol)
                            .font(.caption).foregroundStyle(CategoryColor.color(item.facility.categoryRaw, theme: theme))
                            .frame(width: 22)
                        Text(item.facility.name).font(.subheadline).lineLimit(1)
                        Spacer()
                        Text(LocationManager.formatKm(item.km)).font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding()
        .glassCard(corner: 18)
    }

    private func miniTile(_ title: LocalizedStringKey, _ value: String, _ icon: String, _ g: LinearGradient) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon).font(.title3).foregroundStyle(.white)
            Text(value).font(.system(.title2, design: .rounded).weight(.bold))
                .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
            Text(title).font(.caption).foregroundStyle(.white.opacity(0.9))
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding().frame(height: 120)
        .background(g, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 8, x: 0, y: 4)
    }

    @ViewBuilder
    private func card<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: title)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding().glassCard()
    }

    private func euro(_ v: Double) -> String {
        let f = NumberFormatter(); f.numberStyle = .currency; f.currencyCode = "EUR"
        f.maximumFractionDigits = v < 100 ? 2 : 0
        return f.string(from: NSNumber(value: v)) ?? "€0"
    }
}
