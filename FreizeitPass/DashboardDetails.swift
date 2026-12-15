//
//  DashboardDetails.swift
//  FreizeitPass
//

import SwiftUI
import SwiftData
import Charts

private struct DetailRow: View {
    let label: LocalizedStringKey
    let value: String
    var color: Color = .primary
    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).foregroundStyle(color).bold()
        }
    }
}

// Wiederverwendbare, anklickbare Besuchszeile -> öffnet die Einrichtung
struct VisitRow: View {
    @Bindable var visit: Visit

    var body: some View {
        Group {
            if let facility = visit.facility {
                NavigationLink {
                    FacilityDetailView(facility: facility)
                } label: { rowContent }
            } else {
                rowContent
            }
        }
        .loadsWeather(for: visit)
    }

    private var rowContent: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(Gradients.forCategory(visit.facility?.categoryRaw ?? ""))
                    .frame(width: 40, height: 40)
                Image(systemName: visit.facility?.category.symbol ?? "star.fill")
                    .foregroundStyle(.white).font(.callout)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(visit.facility?.name ?? "—").font(.headline).lineLimit(1)
                HStack(spacing: 8) {
                    Text(visit.date, style: .date)
                    if visit.hasWeather, let code = visit.weatherCode {
                        WeatherBadge(code: code, tempMax: visit.weatherTempMax,
                                     tempMin: visit.weatherTempMin, compact: true)
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
                if visit.effectiveParkingSavedAmount > 0 {
                    Text(String(format: NSLocalizedString("parking_included %@", comment: ""), BonusAmounts.format(visit.effectiveParkingSavedAmount)))
                        .font(.caption2).foregroundStyle(.secondary)
                }
                if !visit.companions.isEmpty {
                    Text(String(format: NSLocalizedString("with_prefix %@", comment: ""), visit.companions))
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(CurrencyFmt.string(visit.savedAmount, fractionDigits: 2))
                .foregroundStyle(Palette.green).bold()
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Amortisation

struct AmortizationDetailView: View {
    @EnvironmentObject var settings: AppSettings
    @Environment(\.theme) var theme
    @Query private var visits: [Visit]

    let totalSaved: Double
    let ticketPrice: Double
    let progress: Double
    let remaining: Double
    let isPaidOff: Bool
    let visitCount: Int
    var profileName: String? = nil

    @State private var shareData: SeasonShareData?

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if let profileName {
                    VStack(spacing: 4) {
                        Label { Text(verbatim: profileName) } icon: { Image(systemName: "person.fill") }
                            .font(.title3.weight(.semibold))
                        Text("dashboard_ring_profile_hint").font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity).padding(.top, 4)
                }
                ZStack {
                    GradientHeader(gradient: isPaidOff ? Gradients.success : Gradients.hero)
                    TicketRing(progress: progress, isPaidOff: isPaidOff)
                        .frame(width: 200, height: 200).padding(.vertical, 20)
                }
                .frame(height: 260)
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))

                VStack(spacing: 0) {
                    DetailRow(label: "stat_saved", value: CurrencyFmt.string(totalSaved, fractionDigits: 2), color: Palette.teal)
                    Divider()
                    DetailRow(label: "ticket_line_label", value: ticketPrice > 0 ? CurrencyFmt.string(ticketPrice, fractionDigits: 2) : "–")
                    Divider()
                    DetailRow(label: isPaidOff ? "stat_profit" : "stat_remaining",
                              value: ticketPrice > 0 ? CurrencyFmt.string(isPaidOff ? totalSaved - ticketPrice : remaining, fractionDigits: 2) : "–",
                              color: isPaidOff ? Palette.green : Palette.orange)
                    Divider()
                    DetailRow(label: "stat_visits", value: "\(visitCount)")
                }
                .padding().glassCard()

                Text(LocalizedStringKey(ticketPrice <= 0 ? "profile_no_price" : (isPaidOff ? "detail_amort_done" : "detail_amort_explain")))
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)

                // Saison-Karte teilen – direkt dort, wo der Erfolg sichtbar ist
                Button {
                    prepareShare()
                } label: {
                    Label("share_season_action", systemImage: "square.and.arrow.up")
                        .font(.headline)
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .foregroundStyle(.white)
                        .background(theme.heroRich, in: RoundedRectangle(cornerRadius: 15))
                        .contentShape(RoundedRectangle(cornerRadius: 15))
                }
                .buttonStyle(.plain)
                .disabled(visitCount == 0)
                .padding(.top, 4)
            }
            .padding()
        }
        .navigationTitle("detail_amort_title")
        .navigationBarTitleDisplayMode(.inline)
        .background(AppBackground())
        .sheet(item: $shareData) { data in
            NavigationStack {
                SeasonCardStudioView(data: data)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("done") { shareData = nil }
                        }
                    }
            }
        }
    }

    private func prepareShare() {
        let start = SeasonManager.currentStart(settings: settings)
        let end = SeasonManager.seasonEnd(for: start)
        shareData = SeasonShareData.build(label: SeasonManager.label(for: start),
                                          ticketPrice: ticketPrice,
                                          visits: visits, from: start, to: end,
                                          profileName: profileName)
    }

}

// MARK: - Prognose

struct ForecastDetailView: View {
    let forecast: Forecast
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 10) {
                    Image(systemName: forecast.isPaidOff ? "checkmark.seal.fill" : "calendar.badge.clock")
                        .font(.system(size: 44)).foregroundStyle(.white)
                    Text(forecast.summaryText).font(.headline).foregroundStyle(.white)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity).padding(28)
                .background(Gradients.sunset, in: RoundedRectangle(cornerRadius: 26, style: .continuous))

                VStack(spacing: 0) {
                    if forecast.savingsPerDay > 0 {
                        DetailRow(label: "detail_per_day", value: CurrencyFmt.string(forecast.savingsPerDay, fractionDigits: 2))
                        Divider()
                    }
                    if let be = forecast.breakEvenDate {
                        DetailRow(label: "detail_breakeven", value: be.formatted(date: .abbreviated, time: .omitted),
                                  color: forecast.reachesBeforeSeasonEnd ? Palette.green : Palette.orange)
                        Divider()
                    }
                    DetailRow(label: "detail_season_end", value: forecast.seasonEnd.formatted(date: .abbreviated, time: .omitted))
                }
                .padding().glassCard()

                Text(forecast.reachesBeforeSeasonEnd ? "detail_forecast_good" : "detail_forecast_warn")
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
            }
            .padding()
        }
        .navigationTitle("forecast_label")
        .navigationBarTitleDisplayMode(.inline)
        .background(AppBackground())
    }
}

// MARK: - Gespart

struct SavedDetailView: View {
    let visits: [Visit]
    let totalSaved: Double

    private var byMonth: [(label: String, total: Double)] {
        let cal = Calendar.current
        var map: [Date: Double] = [:]
        for v in visits {
            let comps = cal.dateComponents([.year, .month], from: v.date)
            if let m = cal.date(from: comps) { map[m, default: 0] += v.savedAmount }
        }
        let df = DateFormatter(); df.dateFormat = "MMM yy"
        return map.keys.sorted().map { (df.string(from: $0), map[$0] ?? 0) }
    }
    private var biggest: Visit? { visits.max { $0.savedAmount < $1.savedAmount } }
    private var avg: Double { visits.isEmpty ? 0 : totalSaved / Double(visits.count) }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                bigNumber(CurrencyFmt.string(totalSaved, fractionDigits: 2), "stat_saved", Gradients.hero)
                if byMonth.count > 0 {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(text: "chart_per_month")
                        Chart(byMonth, id: \.label) { item in
                            BarMark(x: .value("Month", item.label), y: .value("€", item.total))
                                .foregroundStyle(Gradients.hero).cornerRadius(6)
                        }.frame(height: 180)
                    }.padding().glassCard()
                }
                VStack(spacing: 0) {
                    DetailRow(label: "stat_avg_per_visit", value: CurrencyFmt.string(avg, fractionDigits: 2))
                    if let b = biggest, let n = b.facility?.name {
                        Divider()
                        DetailRow(label: "detail_biggest_single",
                                  value: "\(n) · \(CurrencyFmt.string(b.savedAmount, fractionDigits: 2))", color: Palette.green)
                    }
                }.padding().glassCard()
            }.padding()
        }
        .navigationTitle("stat_saved").navigationBarTitleDisplayMode(.inline)
        .background(AppBackground())
    }

    private func bigNumber(_ value: String, _ label: LocalizedStringKey, _ g: LinearGradient) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.system(size: 40, weight: .heavy, design: .rounded)).foregroundStyle(.white)
            Text(label).font(.subheadline).foregroundStyle(.white.opacity(0.9))
        }
        .frame(maxWidth: .infinity).padding(28)
        .background(g, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}

// MARK: - Offen / Gewinn

struct RemainingDetailView: View {
    let remaining: Double
    let totalSaved: Double
    let ticketPrice: Double
    let isPaidOff: Bool
    let forecast: Forecast

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 4) {
                    Text(CurrencyFmt.string(isPaidOff ? totalSaved - ticketPrice : remaining, fractionDigits: 2))
                        .font(.system(size: 40, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                    Text(isPaidOff ? "stat_profit" : "stat_remaining").font(.subheadline).foregroundStyle(.white.opacity(0.9))
                }
                .frame(maxWidth: .infinity).padding(28)
                .background(isPaidOff ? Gradients.success : Gradients.sunset,
                            in: RoundedRectangle(cornerRadius: 26, style: .continuous))

                VStack(alignment: .leading, spacing: 12) {
                    SectionTitle(text: "forecast_label", color: Palette.orange)
                    Text(forecast.summaryText).font(.callout)
                    if forecast.savingsPerDay > 0 && !isPaidOff {
                        Divider()
                        DetailRow(label: "detail_per_day", value: CurrencyFmt.string(forecast.savingsPerDay, fractionDigits: 2))
                        if let be = forecast.breakEvenDate {
                            DetailRow(label: "detail_breakeven", value: be.formatted(date: .abbreviated, time: .omitted))
                        }
                    }
                }.padding().glassCard()

                Text(isPaidOff ? "detail_remaining_done" : "detail_remaining_explain")
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
            }.padding()
        }
        .navigationTitle(isPaidOff ? "stat_profit" : "stat_remaining").navigationBarTitleDisplayMode(.inline)
        .background(AppBackground())
    }
}

// MARK: - Besuche gesamt (FIX: Zeilen jetzt anklickbar)

struct VisitsDetailView: View {
    let visits: [Visit]
    @EnvironmentObject private var settings: AppSettings
    @Query(sort: \Trip.date) private var trips: [Trip]
    private var plannedTrips: [Trip] { trips.filter { !$0.isPast } }
    var body: some View {
        List {
            Section {
                Text(String(format: NSLocalizedString("current_ticket_season %@", comment: ""),
                            SeasonManager.label(for: SeasonManager.currentStart(settings: settings))))
                    .font(.caption).foregroundStyle(.secondary)
                if visits.isEmpty {
                    Text("no_visits_current_season").foregroundStyle(.secondary)
                } else {
                    ForEach(visits) { v in VisitRow(visit: v) }
                }
            } header: { Text("stat_visits") }
            if !plannedTrips.isEmpty {
                Section("trips_upcoming") {
                    ForEach(plannedTrips) { trip in PlannedTripRow(trip: trip) }
                }
            }
            Section {
                NavigationLink { PreviousTicketVisitsView() } label: {
                    Label("previous_ticket_visits", systemImage: "archivebox")
                }
            }
        }
        .navigationTitle("stat_visits").navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(AppBackground())
    }
}

// MARK: - Letzte 30 Tage (FIX: Zeilen jetzt anklickbar)

struct RecentDetailView: View {
    let visits: [Visit]
    private var recent: [Visit] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
        return visits.filter { $0.date >= cutoff && $0.date <= Date() }
    }
    private var recentSaved: Double { recent.reduce(0) { $0 + $1.savedAmount } }

    var body: some View {
        List {
            Section {
                HStack {
                    VStack(alignment: .leading) {
                        Text("\(recent.count)").font(.system(size: 34, weight: .heavy, design: .rounded))
                            .foregroundStyle(Palette.violet)
                        Text("detail_visits_last30").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing) {
                        Text(CurrencyFmt.string(recentSaved, fractionDigits: 2)).font(.title3.bold())
                            .foregroundStyle(Palette.teal)
                        Text("stat_saved").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            if recent.isEmpty {
                Section { Text("detail_no_recent").foregroundStyle(.secondary) }
            } else {
                Section("stat_visits") {
                    ForEach(recent) { v in VisitRow(visit: v) }
                }
            }
        }
        .navigationTitle("stat_last30").navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(AppBackground())
    }
}


struct PreviousTicketVisitsView: View {
    @EnvironmentObject private var settings: AppSettings
    @Query(sort: \Visit.date, order: .reverse) private var allVisits: [Visit]
    private var grouped: [Date: [Visit]] {
        let start = SeasonManager.currentStart(settings: settings)
        return Dictionary(grouping: allVisits.filter { $0.date < start }) {
            SeasonManager.seasonStart(containing: $0.date)
        }
    }
    var body: some View {
        List {
            if grouped.isEmpty {
                ContentUnavailableView("previous_ticket_empty", systemImage: "archivebox")
            }
            ForEach(grouped.keys.sorted(by: >), id: \.self) { start in
                Section(SeasonManager.label(for: start)) {
                    ForEach(grouped[start] ?? []) { visit in VisitRow(visit: visit) }
                }
            }
        }
        .navigationTitle("previous_ticket_visits")
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(AppBackground())
    }
}
