//
//  DashboardView.swift
//  FreizeitPass
//

import SwiftUI
import SwiftData
import WidgetKit

struct DashboardView: View {
    @EnvironmentObject var settings: AppSettings
    @Environment(\.theme) var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(sort: \Visit.date, order: .reverse) private var visits: [Visit]
    @Query(sort: \TicketProfile.sortIndex) private var profiles: [TicketProfile]
    @State private var showPaywall = false
    @State private var paywallFeature: ProFeature = .general
    @State private var selectedSavingsProfileID: PersistentIdentifier?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Läuft die eingestellte Saison bereits ab? Dann einmal freundlich erinnern.
    private var seasonIsOver: Bool {
        Date() > SeasonManager.seasonEnd(for: SeasonManager.startToArchive(settings: settings))
    }

    @ViewBuilder
    private var seasonEndedBanner: some View {
        if seasonIsOver {
            NavigationLink { SeasonArchiveView() } label: {
                HStack(spacing: 12) {
                    Image(systemName: "archivebox.fill")
                        .font(.subheadline).foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(Color.orange, in: RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("season_over_title").font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text("season_over_hint").font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
                .padding()
                .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
                .contentShape(RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
        }
    }

    // Nur Besuche der laufenden Saison zählen – ältere gehören zum archivierten Ticket.
    private var seasonVisits: [Visit] {
        visits.filter { SeasonManager.isInCurrentSeason($0.date, settings: settings) }
    }
    private var totalSaved: Double { seasonVisits.reduce(0) { $0 + $1.savedAmount } }
    // Effektiver Ticketpreis: Summe der Profilpreise (falls Profile mit Preis vorhanden), sonst manueller Wert.
    private var effectiveTicketPrice: Double {
        let profileSum = profiles.reduce(0) { $0 + $1.price }
        return profileSum > 0 ? profileSum : settings.ticketPrice
    }
    private var hasTicketPrice: Bool { effectiveTicketPrice > 0 }
    private var progress: Double {
        guard effectiveTicketPrice > 0 else { return 0 }
        return min(1, totalSaved / effectiveTicketPrice)
    }
    private var remaining: Double { max(0, effectiveTicketPrice - totalSaved) }
    private var isPaidOff: Bool { effectiveTicketPrice > 0 && totalSaved >= effectiveTicketPrice }

    // Die Profilwahl betrifft den Ring und seine Details. Gesamtstatistik und
    // Widget behalten ihren gemeinsamen Überblick über alle Tickets.
    private var selectedSavingsProfile: TicketProfile? {
        guard profiles.count > 1 else { return nil }
        return profiles.first { $0.persistentModelID == selectedSavingsProfileID }
    }
    private var ringSaved: Double {
        selectedSavingsProfile.map { savedForProfile($0) } ?? totalSaved
    }
    private var ringTicketPrice: Double {
        selectedSavingsProfile?.price ?? effectiveTicketPrice
    }
    private var ringProgress: Double {
        guard ringTicketPrice > 0 else { return 0 }
        return min(1, max(0, ringSaved / ringTicketPrice))
    }
    private var ringRemaining: Double { max(0, ringTicketPrice - ringSaved) }
    private var ringIsPaidOff: Bool { ringTicketPrice > 0 && ringSaved >= ringTicketPrice }
    private var ringVisitCount: Int {
        guard let profile = selectedSavingsProfile else { return seasonVisits.count }
        return seasonVisits.filter { $0.includesProfile(named: profile.name) }.count
    }

    private var forecast: Forecast {
        Forecast(totalSaved: totalSaved, ticketPrice: effectiveTicketPrice,
                 seasonStart: settings.seasonStart, visitDates: seasonVisits.map { $0.date })
    }
    private var recentCount: Int {
        let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
        return seasonVisits.filter { $0.date >= cutoff && $0.date <= Date() }.count
    }
    private var lastVisit: Visit? { seasonVisits.first }

    private var dashboardTitle: String {
        let trimmed = settings.userName.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            return NSLocalizedString("nav_overview", comment: "")
        }
        return String(format: NSLocalizedString("nav_overview_named %@", comment: ""), trimmed)
    }

    private var greetingText: String {
        let base = NSLocalizedString(greetingKey, comment: "")
        let name = settings.userName.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? base : "\(base), \(name)"
    }
    private var greetingKey: String {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 5..<11: return "greeting_morning"
        case 11..<17: return "greeting_day"
        case 17..<22: return "greeting_evening"
        default: return "greeting_night"
        }
    }

    var body: some View {
        NavigationStack {
            AdaptiveDashboardLayout {
                DashboardWidthReader { width in dashboardSummary(width: width) }
            } activity: {
                DashboardWidthReader { width in dashboardActivity(width: width) }
            }
            .navigationTitle(dashboardTitle)
            // Bewertung erst nach einem Erfolgsmoment erfragen
            .reviewPrompt(visitCount: seasonVisits.count, isPaidOff: isPaidOff)
            .navigationBarTitleDisplayMode(.large)
            .background(AppBackground())
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if settings.isPro {
                        NavigationLink { TripCalendarView() } label: { Image(systemName: "calendar") }
                    } else {
                        Button { paywallFeature = .calendar; showPaywall = true } label: {
                            Image(systemName: "calendar")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if settings.isPro {
                        NavigationLink { StatsView() } label: { Image(systemName: "chart.bar.fill") }
                    } else {
                        Button { paywallFeature = .statistics; showPaywall = true } label: {
                            Image(systemName: "chart.bar.fill")
                        }
                    }
                }
            }
            .sheet(isPresented: $showPaywall) { PaywallView(highlighted: paywallFeature) }
            .onAppear { pushToWidget() }
            .onChange(of: visits.count) { _, _ in pushToWidget() }
            .onChange(of: settings.ticketPrice) { _, _ in pushToWidget() }
            .onChange(of: settings.seasonStartTimestamp) { _, _ in pushToWidget() }
            .onChange(of: SeasonManager.currentStart(settings: settings)) { _, _ in pushToWidget() }
            .onChange(of: totalSaved) { _, _ in pushToWidget() }
            .onChange(of: effectiveTicketPrice) { _, _ in pushToWidget() }
        }
    }

    private func metricColumns(width: CGFloat) -> [GridItem] {
        let count = dynamicTypeSize.isAccessibilitySize || width < 330 ? 1 : 2
        return Array(repeating: GridItem(.flexible(), spacing: 14), count: count)
    }

    private var dashboardGreeting: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                greetingLabels.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 8)
                seasonChip
            }
            VStack(alignment: .leading, spacing: 12) {
                greetingLabels
                seasonChip
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 4)
    }

    private var greetingLabels: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(greetingText).font(.title3.weight(.semibold))
            Text(Date(), format: .dateTime.weekday(.wide).day().month())
                .font(.caption).foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func dashboardSummary(width: CGFloat) -> some View {
        VStack(spacing: 18) {

            dashboardGreeting

            // HERO: großer Verlaufs-Header mit Ring
            heroSection(width: width)
            Text(String(format: NSLocalizedString("current_ticket_season %@", comment: ""),
                        SeasonManager.label(for: SeasonManager.currentStart(settings: settings))))
                .font(.caption).foregroundStyle(.secondary)

            seasonEndedBanner
        }
    }

    private func dashboardActivity(width: CGFloat) -> some View {
        VStack(spacing: 18) {
            // Prognose-Banner
            if profiles.count > 1 {
                HStack {
                    Label("dashboard_total_overview", systemImage: "person.2.fill")
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 4)
            }
            NavigationLink { ForecastDetailView(forecast: forecast) } label: {
                forecastBanner
            }.buttonStyle(.plain)

            // „Was mache ich heute?" – volle Breite, eigene Links darin
            TodaySuggestionCard()

            // Eigene native Karte; keine Überlagerung der Ersparnis oder Navigation.
            InlineAdRow(slot: .dashboard, position: 0)

            // Bunte Kennzahl-Kacheln
            LazyVGrid(columns: metricColumns(width: width), spacing: 14) {
                NavigationLink {
                    SavedDetailView(visits: seasonVisits, totalSaved: totalSaved)
                } label: {
                    ColorTile(title: "stat_saved", value: euro(totalSaved),
                              icon: "eurosign.circle.fill", gradient: Gradients.hero, accent: Palette.blue)
                }.buttonStyle(.plain)

                NavigationLink {
                    RemainingDetailView(remaining: remaining, totalSaved: totalSaved,
                                        ticketPrice: effectiveTicketPrice, isPaidOff: isPaidOff, forecast: forecast)
                } label: {
                    ColorTile(title: !hasTicketPrice ? "stat_no_ticket" : (isPaidOff ? "stat_profit" : "stat_remaining"),
                              value: !hasTicketPrice ? "–" : euro(isPaidOff ? totalSaved - effectiveTicketPrice : remaining),
                              icon: !hasTicketPrice ? "questionmark.circle.fill" : (isPaidOff ? "arrow.up.circle.fill" : "hourglass"),
                              gradient: !hasTicketPrice ? Gradients.hero : (isPaidOff ? Gradients.success : Gradients.sunset),
                              accent: !hasTicketPrice ? Palette.blue : (isPaidOff ? Palette.green : Palette.orange))
                }.buttonStyle(.plain)

                NavigationLink {
                    VisitsDetailView(visits: seasonVisits)
                } label: {
                    ColorTile(title: "stat_visits", value: "\(seasonVisits.count)",
                              icon: "checkmark.seal.fill",
                              gradient: LinearGradient(colors: [Palette.blue, Palette.indigo],
                                                       startPoint: .topLeading, endPoint: .bottomTrailing), accent: Palette.indigo)
                }.buttonStyle(.plain)

                NavigationLink {
                    RecentDetailView(visits: seasonVisits)
                } label: {
                    ColorTile(title: "stat_last30", value: "\(recentCount)",
                              icon: "calendar",
                              gradient: LinearGradient(colors: [Palette.violet, Palette.pink],
                                                       startPoint: .topLeading, endPoint: .bottomTrailing), accent: Palette.pink)
                }.buttonStyle(.plain)
            }

            // Ticket-Profile-Übersicht (wenn mehrere Tickets)
            if !profiles.isEmpty {
                NavigationLink { TicketProfilesView() } label: {
                    profilesCard
                }.buttonStyle(.plain)
            }

            // Letzter Besuch
            if let last = lastVisit, let facility = last.facility {
                NavigationLink { FacilityDetailView(facility: facility) } label: {
                    lastVisitCard(name: facility.name, visit: last)
                }.buttonStyle(.plain)
            }

        }
    }

    // MARK: Hero

    private var profilesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("dash_profiles_title", systemImage: "person.2.fill").font(.headline)
                Spacer()
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
            }
            ForEach(profiles) { p in
                let saved = savedForProfile(p)
                let prog = p.price > 0 ? min(1, saved / p.price) : 0
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        profileAvatar(p)
                        Text(p.name).font(.subheadline.weight(.medium))
                        Spacer()
                        if p.price > 0 {
                            Text("\(Int(prog * 100))%").font(.subheadline.weight(.semibold))
                                .foregroundStyle(prog >= 1 ? theme.success : .primary)
                        }
                    }
                    if p.price > 0 {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.gray.opacity(0.18)).frame(height: 7)
                                Capsule().fill(prog >= 1 ? AnyShapeStyle(theme.successGrad) : AnyShapeStyle(Color(hex: p.colorHex) ?? theme.c2))
                                    .frame(width: geo.size.width * prog, height: 7)
                            }
                        }.frame(height: 7)
                        Text("\(BonusAmounts.format(saved)) / \(BonusAmounts.format(p.price))").font(.caption2).foregroundStyle(.secondary)
                    } else {
                        Text(BonusAmounts.format(saved)).font(.subheadline.weight(.semibold))
                        Text("profile_no_price").font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding().glassCard()
    }

    // Großer animierter Saison-Schalter (Sonne ↔ Schnee)
    private var seasonChip: some View {
        SeasonSwitch(selection: $settings.seasonFilter)
    }

    // Kleiner Profil-Avatar: Foto > Symbol > Farbpunkt
    @ViewBuilder
    private func profileAvatar(_ p: TicketProfile) -> some View {
        if let data = p.photoData, let img = UIImage(data: data) {
            Image(uiImage: img).resizable().scaledToFill()
                .frame(width: 22, height: 22).clipShape(Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.5), lineWidth: 1))
        } else if !p.symbolName.isEmpty {
            ZStack {
                Circle().fill(Color(hex: p.colorHex) ?? theme.c2).frame(width: 22, height: 22)
                Image(systemName: p.symbolName).font(.system(size: 11)).foregroundStyle(.white)
            }
        } else {
            Circle().fill(Color(hex: p.colorHex) ?? theme.c2).frame(width: 18, height: 18)
        }
    }

    private func savedForProfile(_ p: TicketProfile) -> Double {
        BonusAmounts.total(seasonVisits.map { $0.saved(for: p.name) })
    }

    private var profilesCardEnd: some View { EmptyView() }

    private func heroSection(width: CGFloat) -> some View {
        VStack(spacing: 16) {
            if profiles.count > 1 { savingsProfileSelector }
            NavigationLink {
                AmortizationDetailView(totalSaved: ringSaved, ticketPrice: ringTicketPrice,
                                       progress: ringProgress, remaining: ringRemaining,
                                       isPaidOff: ringIsPaidOff, visitCount: ringVisitCount,
                                       profileName: selectedSavingsProfile?.name)
            } label: {
                heroRingContent(width: width)
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 18)
        .padding(.bottom, 22)
        .background { GradientHeader(gradient: ringIsPaidOff ? theme.successGrad : theme.heroRich) }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous)
            .strokeBorder(.white.opacity(0.18), lineWidth: 1))
        .shadow(color: (ringIsPaidOff ? Palette.green : Palette.blue).opacity(0.35),
                radius: 22, x: 0, y: 12)
    }

    private var savingsProfileSelector: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("dashboard_ring_selector")
                .font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 22)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    savingsProfileButton(nil)
                    ForEach(profiles) { profile in savingsProfileButton(profile) }
                }
                .padding(.horizontal, 18)
            }
        }
    }

    private func savingsProfileButton(_ profile: TicketProfile?) -> some View {
        let selected = selectedSavingsProfile?.persistentModelID == profile?.persistentModelID
        return Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                selectedSavingsProfileID = profile?.persistentModelID
            }
        } label: {
            HStack(spacing: 7) {
                if let profile {
                    profileAvatar(profile)
                    Text(verbatim: profile.name)
                } else {
                    Image(systemName: "person.2.fill")
                    Text("dashboard_ring_all")
                }
            }
            .font(.subheadline.weight(selected ? .semibold : .medium))
            .foregroundStyle(selected ? Color.primary : Color.white)
            .lineLimit(1)
            .padding(.horizontal, 13)
            .frame(minHeight: 44)
            .background(selected ? Color(.systemBackground) : Color.white.opacity(0.13), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(selected ? 0.65 : 0.25), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityHint(Text("dashboard_ring_selector_hint"))
    }

    private func heroRingContent(width: CGFloat) -> some View {
        VStack(spacing: 12) {
            if let profile = selectedSavingsProfile {
                HStack(spacing: 8) {
                    profileAvatar(profile)
                    Text(verbatim: profile.name).font(.headline)
                        .lineLimit(2).multilineTextAlignment(.center)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 22)
            }
            SeasonalFillRing(progress: ringProgress, isPaidOff: ringIsPaidOff,
                             season: settings.seasonFilter, themeId: settings.themeId)
                .frame(width: 210, height: 210)
                .scaleEffect(min(1, max(0.5, (width - 48) / 210)))
                .frame(width: min(210, max(105, width - 48)),
                       height: min(210, max(105, width - 48)))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("dashboard_ring_progress"))
                .accessibilityValue(Text("\(Int(ringProgress * 100))%"))

            VStack(spacing: 6) {
                if ringIsPaidOff {
                    Label("ticket_paid_off", systemImage: "checkmark.seal.fill")
                        .font(.subheadline.weight(.semibold))
                }
                if ringTicketPrice > 0 {
                    Text(CurrencyFmt.string(ringSaved, fractionDigits: 2) + " / "
                         + CurrencyFmt.string(ringTicketPrice, fractionDigits: 2))
                        .font(.headline).monospacedDigit()
                } else {
                    Text(CurrencyFmt.string(ringSaved, fractionDigits: 2))
                        .font(.title3.bold()).monospacedDigit()
                    Text(LocalizedStringKey(selectedSavingsProfile == nil ? "dashboard_set_ticket_price" : "profile_no_price"))
                        .font(.caption)
                }
                Text(LocalizedStringKey(selectedSavingsProfile == nil ? "dashboard_ring_total_hint" : "dashboard_ring_profile_hint"))
                    .font(.caption).foregroundStyle(.white.opacity(0.8))
            }
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 22)

            HStack(spacing: 4) {
                Text("tap_for_details")
                Image(systemName: "chevron.right")
            }
            .font(.caption2).foregroundStyle(.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    private var forecastBanner: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(hasTicketPrice ? Gradients.sunset : Gradients.hero).frame(width: 48, height: 48)
                Image(systemName: hasTicketPrice ? "calendar.badge.clock" : "ticket")
                    .foregroundStyle(.white).font(.title3)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("forecast_label").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(hasTicketPrice ? forecast.summaryText : NSLocalizedString("forecast_no_ticket", comment: ""))
                    .font(.subheadline.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
        }
        .padding()
        .glassCard(corner: 20)
    }

    private func lastVisitCard(name: String, visit: Visit) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(Gradients.forCategory(visit.facility?.categoryRaw ?? ""))
                    .frame(width: 48, height: 48)
                Image(systemName: visit.facility?.category.symbol ?? "star.fill")
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("last_visit_label").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(name).font(.headline)
                Text(visit.date, style: .date).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(euro(visit.savedAmount)).foregroundStyle(Palette.green).bold()
        }
        .padding()
        .glassCard(corner: 20)
    }

    private func pushToWidget() {
        WidgetBridge.update(totalSaved: totalSaved, ticketPrice: effectiveTicketPrice,
                            visitCount: seasonVisits.count,
                            lastVisitName: lastVisit?.facility?.name,
                            seasonEnd: forecast.seasonEnd)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func euro(_ v: Double) -> String { CurrencyFmt.string(v) }
}

// MARK: - Saisonale animierte Füllanzeige

struct SeasonalFillRing: View {
    let progress: Double
    let isPaidOff: Bool
    let season: String   // "summer" | "winter" | "all"
    var themeId: String = ""

    @State private var wavePhase: CGFloat = 0
    @State private var shimmer = false
    @State private var snowAnimate = false

    // Winter-Designs erzwingen Schnee – unabhängig vom Saison-Filter
    private static let winterThemes: Set<String> = ["winter", "glacier", "midnight"]
    private static let summerThemes: Set<String> = ["summer", "ocean", "sunset"]

    private var effectiveSeason: String {
        // 1) Explizit gewählter Filter hat Vorrang
        if season == "summer" { return "summer" }
        if season == "winter" { return "winter" }
        // 2) Bei "all": Design entscheidet, sonst aktuelle Jahreszeit
        if Self.winterThemes.contains(themeId) { return "winter" }
        if Self.summerThemes.contains(themeId) { return "summer" }
        return Season.current == .summer ? "summer" : "winter"
    }

    var body: some View {
        ZStack {
            // Außenskala (Ticket-Perforierung)
            ForEach(0..<44, id: \.self) { i in
                let active = Double(i) / 44.0 <= progress
                Capsule()
                    .fill(active ? Color.white : Color.white.opacity(0.25))
                    .frame(width: 3, height: 11)
                    .offset(y: -96)
                    .rotationEffect(.degrees(Double(i) / 44.0 * 360))
            }

            // Track
            Circle().stroke(.white.opacity(0.22), lineWidth: 16).frame(width: 152, height: 152)

            // Themen-spezifische Füllung
            themedFill

            // Zentrum
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(Int(progress * 100))")
                        .font(.system(size: 50, weight: .heavy, design: .rounded))
                        .contentTransition(.numericText())
                    Text("%").font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.8))
                }
                .foregroundStyle(.white)
                Image(systemName: fillStyle.centerSymbol)
                    .font(.caption).foregroundStyle(.white.opacity(0.85))
            }
        }
        .onAppear {
            withAnimation(.linear(duration: 2.2).repeatForever(autoreverses: false)) { wavePhase = 1 }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { shimmer = true }
            snowAnimate = true
        }
    }

    // Welche Füllung? Primär nach Design, sonst nach Saison.
    private enum FillStyle {
        case water, snow, forest, sunset, ice, ocean, trees, night
        var centerSymbol: String {
            switch self {
            case .water: return "drop.fill"
            case .snow, .ice: return "snowflake"
            case .forest, .trees: return "leaf.fill"
            case .sunset: return "sun.haze.fill"
            case .ocean: return "water.waves"
            case .night: return "moon.stars.fill"
            }
        }
    }

    private var fillStyle: FillStyle {
        // Design bestimmt die Optik (aussagekräftiger als nur Saison)
        switch themeId {
        case "summer": return .water
        case "winter": return .snow
        case "glacier": return .ice
        case "ocean": return .ocean
        case "sunset": return .sunset
        case "forest": return .trees
        case "alpine": return .forest
        case "midnight": return .night
        default:
            return effectiveSeason == "summer" ? .water : .snow
        }
    }

    @ViewBuilder
    private var themedFill: some View {
        switch fillStyle {
        case .water:  liquidFill
        case .snow:   snowFill
        case .ice:    iceFill
        case .ocean:  oceanFill
        case .sunset: sunsetFill
        case .forest: forestFill
        case .trees:  treesFill
        case .night:  nightFill
        }
    }

    // Flüssigkeits-Füllung (Sommer)
    private var liquidFill: some View {
        WaterWave(progress: progress, phase: wavePhase)
            .fill(LinearGradient(colors: [Color(red: 0.5, green: 0.85, blue: 1.0), Color(red: 0.2, green: 0.6, blue: 0.95)],
                                 startPoint: .top, endPoint: .bottom))
            .clipShape(Circle())
            .frame(width: 136, height: 136)
            .overlay(Circle().stroke(.white.opacity(0.5), lineWidth: 2).frame(width: 136, height: 136))
    }

    // Schnee-Füllung mit fallenden Flocken (Winter)
    private var snowFill: some View {
        ZStack {
            // Schnee-Pegel steigt mit Fortschritt
            WaterWave(progress: progress, phase: wavePhase * 0.5)
                .fill(LinearGradient(colors: [.white, Color(red: 0.82, green: 0.92, blue: 1.0)],
                                     startPoint: .top, endPoint: .bottom))
                .clipShape(Circle())
                .frame(width: 136, height: 136)
            // Fallende Schneeflocken im Kreis
            SnowfallView(animate: snowAnimate)
                .clipShape(Circle())
                .frame(width: 136, height: 136)
            Circle().stroke(.white.opacity(0.6), lineWidth: 2).frame(width: 136, height: 136)
            // dezenter Glanz am Rand
            Circle().stroke(.white.opacity(shimmer ? 0.7 : 0.25), lineWidth: 3)
                .frame(width: 152, height: 152)
        }
    }

    // Eis-Füllung (Gletscher): türkis-weißes Eis mit Glanz-Facetten
    private var iceFill: some View {
        ZStack {
            WaterWave(progress: progress, phase: wavePhase * 0.4)
                .fill(LinearGradient(colors: [Color(red: 0.80, green: 0.96, blue: 0.98),
                                              Color(red: 0.45, green: 0.80, blue: 0.88)],
                                     startPoint: .top, endPoint: .bottom))
                .clipShape(Circle())
                .frame(width: 136, height: 136)
            // Eis-Facetten (statische Kristall-Kanten)
            IceFacets()
                .stroke(.white.opacity(0.55), lineWidth: 1.2)
                .clipShape(Circle())
                .frame(width: 136, height: 136)
            // wandernder Glanz
            Circle().trim(from: shimmer ? 0.0 : 0.15, to: shimmer ? 0.2 : 0.35)
                .stroke(.white.opacity(0.8), lineWidth: 4)
                .frame(width: 120, height: 120).blur(radius: 2)
            Circle().stroke(.white.opacity(0.6), lineWidth: 2).frame(width: 136, height: 136)
        }
    }

    // Ozean-Füllung: kräftigere, doppelte Wellen
    private var oceanFill: some View {
        ZStack {
            WaterWave(progress: progress, phase: wavePhase, amplitude: 9)
                .fill(LinearGradient(colors: [Color(red: 0.20, green: 0.55, blue: 0.85),
                                              Color(red: 0.05, green: 0.30, blue: 0.60)],
                                     startPoint: .top, endPoint: .bottom))
                .clipShape(Circle())
                .frame(width: 136, height: 136)
            WaterWave(progress: progress, phase: wavePhase + 0.5, amplitude: 6)
                .fill(Color.white.opacity(0.25))
                .clipShape(Circle())
                .frame(width: 136, height: 136)
            Circle().stroke(.white.opacity(0.5), lineWidth: 2).frame(width: 136, height: 136)
        }
    }

    // Sonnenuntergang-Füllung: warmer Verlauf + pulsierende Sonne + Strahlen
    private var sunsetFill: some View {
        ZStack {
            WaterWave(progress: progress, phase: wavePhase * 0.5)
                .fill(LinearGradient(colors: [Color(red: 1.0, green: 0.75, blue: 0.35),
                                              Color(red: 0.95, green: 0.35, blue: 0.45),
                                              Color(red: 0.55, green: 0.2, blue: 0.5)],
                                     startPoint: .top, endPoint: .bottom))
                .clipShape(Circle())
                .frame(width: 136, height: 136)
            // Sonne
            Circle().fill(RadialGradient(colors: [.white, Color(red: 1.0, green: 0.85, blue: 0.5).opacity(0.0)],
                                         center: .center, startRadius: 2, endRadius: shimmer ? 34 : 26))
                .frame(width: 60, height: 60).offset(y: 20)
            Circle().stroke(.white.opacity(0.5), lineWidth: 2).frame(width: 136, height: 136)
        }
    }

    // Alpin-Füllung: Wald am Pegel + fallende Blätter
    private var forestFill: some View {
        ZStack {
            WaterWave(progress: progress, phase: wavePhase * 0.5)
                .fill(LinearGradient(colors: [Color(red: 0.45, green: 0.78, blue: 0.55),
                                              Color(red: 0.15, green: 0.5, blue: 0.35)],
                                     startPoint: .top, endPoint: .bottom))
                .clipShape(Circle())
                .frame(width: 136, height: 136)
            FallingLeaves(animate: snowAnimate, symbol: "leaf.fill",
                          tint: Color(red: 0.85, green: 0.95, blue: 0.7))
                .clipShape(Circle()).frame(width: 136, height: 136)
            Circle().stroke(.white.opacity(0.5), lineWidth: 2).frame(width: 136, height: 136)
        }
    }

    // Wald-Füllung: Baumsilhouetten-Reihe am Pegel
    private var treesFill: some View {
        ZStack {
            WaterWave(progress: progress, phase: wavePhase * 0.4)
                .fill(LinearGradient(colors: [Color(red: 0.35, green: 0.62, blue: 0.42),
                                              Color(red: 0.10, green: 0.38, blue: 0.28)],
                                     startPoint: .top, endPoint: .bottom))
                .clipShape(Circle())
                .frame(width: 136, height: 136)
            // Tannen-Silhouetten treiben leicht
            Treeline(phase: wavePhase)
                .fill(Color(red: 0.06, green: 0.25, blue: 0.18).opacity(0.55))
                .clipShape(Circle())
                .frame(width: 136, height: 136)
            FallingLeaves(animate: snowAnimate, symbol: "leaf.fill",
                          tint: Color(red: 0.95, green: 0.85, blue: 0.5))
                .clipShape(Circle()).frame(width: 136, height: 136)
            Circle().stroke(.white.opacity(0.5), lineWidth: 2).frame(width: 136, height: 136)
        }
    }

    // Mitternacht-Füllung: tiefe Nacht mit funkelnden Sternen + Mond
    private var nightFill: some View {
        ZStack {
            WaterWave(progress: progress, phase: wavePhase * 0.35)
                .fill(LinearGradient(colors: [Color(red: 0.16, green: 0.18, blue: 0.42),
                                              Color(red: 0.05, green: 0.05, blue: 0.18)],
                                     startPoint: .top, endPoint: .bottom))
                .clipShape(Circle())
                .frame(width: 136, height: 136)
            // Funkelnde Sterne
            Starfield(twinkle: shimmer)
                .clipShape(Circle())
                .frame(width: 136, height: 136)
            // Mondsichel
            Image(systemName: "moon.fill")
                .font(.system(size: 20))
                .foregroundStyle(Color(red: 1.0, green: 0.96, blue: 0.8).opacity(0.9))
                .offset(x: 30, y: -26)
            Circle().stroke(.white.opacity(0.4), lineWidth: 2).frame(width: 136, height: 136)
        }
    }
}

// Fallende Schneeflocken
struct SnowfallView: View {
    let animate: Bool
    private let flakes = 14
    var body: some View {
        GeometryReader { geo in
            ForEach(0..<flakes, id: \.self) { i in
                SnowFlake(index: i, total: flakes, size: geo.size, animate: animate)
            }
        }
    }
}

struct SnowFlake: View {
    let index: Int
    let total: Int
    let size: CGSize
    let animate: Bool
    @State private var fall = false

    private var startX: CGFloat { size.width * CGFloat(index) / CGFloat(total) }
    private var drift: CGFloat { CGFloat((index % 3) - 1) * 10 }
    private var flakeSize: CGFloat { [4, 6, 8][index % 3] }
    private var duration: Double { [3.0, 4.2, 5.1][index % 3] }
    private var delay: Double { Double(index) * 0.25 }

    var body: some View {
        Image(systemName: "snowflake")
            .font(.system(size: flakeSize))
            .foregroundStyle(.white.opacity(0.9))
            .position(x: startX + (fall ? drift : 0), y: fall ? size.height + 10 : -10)
            .onAppear {
                guard animate else { return }
                withAnimation(.linear(duration: duration).repeatForever(autoreverses: false).delay(delay)) {
                    fall = true
                }
            }
    }
}

// Funkelnde Sterne (Mitternacht)
struct Starfield: View {
    let twinkle: Bool
    private let stars = 16
    var body: some View {
        GeometryReader { geo in
            ForEach(0..<stars, id: \.self) { i in
                let x = CGFloat((i * 37) % 100) / 100 * geo.size.width
                let y = CGFloat((i * 53) % 100) / 100 * geo.size.height
                let s: CGFloat = [1.5, 2.0, 2.6][i % 3]
                Circle()
                    .fill(.white)
                    .frame(width: s, height: s)
                    .opacity(twinkle ? (i % 2 == 0 ? 0.9 : 0.3) : (i % 2 == 0 ? 0.3 : 0.9))
                    .position(x: x, y: y)
            }
        }
    }
}

// Fallende Blätter (Alpin/Wald)
struct FallingLeaves: View {
    let animate: Bool
    var symbol: String = "leaf.fill"
    var tint: Color = .white
    private let count = 10
    var body: some View {
        GeometryReader { geo in
            ForEach(0..<count, id: \.self) { i in
                FallingLeaf(index: i, total: count, size: geo.size, animate: animate,
                            symbol: symbol, tint: tint)
            }
        }
    }
}

struct FallingLeaf: View {
    let index: Int
    let total: Int
    let size: CGSize
    let animate: Bool
    let symbol: String
    let tint: Color
    @State private var fall = false
    @State private var spin = false

    private var startX: CGFloat { size.width * CGFloat(index) / CGFloat(total) }
    private var drift: CGFloat { CGFloat((index % 3) - 1) * 14 }
    private var leafSize: CGFloat { [7, 9, 11][index % 3] }
    private var duration: Double { [3.4, 4.6, 5.4][index % 3] }
    private var delay: Double { Double(index) * 0.3 }

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: leafSize))
            .foregroundStyle(tint.opacity(0.9))
            .rotationEffect(.degrees(spin ? 180 : -60))
            .position(x: startX + (fall ? drift : 0), y: fall ? size.height + 10 : -10)
            .onAppear {
                guard animate else { return }
                withAnimation(.linear(duration: duration).repeatForever(autoreverses: false).delay(delay)) {
                    fall = true
                }
                withAnimation(.easeInOut(duration: duration * 0.5).repeatForever(autoreverses: true).delay(delay)) {
                    spin = true
                }
            }
    }
}

// Eis-Facetten (statische Kristall-Kanten für Gletscher)
struct IceFacets: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let pts = [
            CGPoint(x: rect.midX, y: rect.minY + 8),
            CGPoint(x: rect.maxX - 18, y: rect.midY - 14),
            CGPoint(x: rect.maxX - 24, y: rect.maxY - 30),
            CGPoint(x: rect.midX + 6, y: rect.maxY - 12),
            CGPoint(x: rect.minX + 22, y: rect.maxY - 26),
            CGPoint(x: rect.minX + 16, y: rect.midY + 6)
        ]
        for pt in pts {
            p.move(to: c)
            p.addLine(to: pt)
        }
        // Verbindungen zwischen benachbarten Facetten
        p.addLines(pts + [pts[0]])
        return p
    }
}

// Tannen-Silhouetten-Reihe (Wald)
struct Treeline: Shape {
    var phase: CGFloat
    var animatableData: CGFloat {
        get { phase }
        set { phase = newValue }
    }
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let baseY = rect.maxY - rect.height * 0.06
        let n = 6
        let w = rect.width / CGFloat(n)
        for i in 0..<n {
            let x = w * (CGFloat(i) + 0.5)
            let sway = sin((CGFloat(i) / CGFloat(n) + phase) * 2 * .pi) * 2
            let h: CGFloat = 20 + CGFloat(i % 3) * 8
            // einfaches Dreieck als Tanne
            p.move(to: CGPoint(x: x - 8 + sway, y: baseY))
            p.addLine(to: CGPoint(x: x + sway, y: baseY - h))
            p.addLine(to: CGPoint(x: x + 8 + sway, y: baseY))
            p.closeSubpath()
        }
        return p
    }
}

// Wellenform für die Sommer-Füllung
struct WaterWave: Shape {
    var progress: Double
    var phase: CGFloat
    var amplitude: CGFloat = 0   // 0 = automatisch aus Höhe
    var animatableData: CGFloat {
        get { phase }
        set { phase = newValue }
    }
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let waterLevel = rect.height * (1 - progress)
        let amp = amplitude > 0 ? amplitude : max(2, rect.height * 0.03)
        let wavelength = rect.width
        p.move(to: CGPoint(x: 0, y: waterLevel))
        for x in stride(from: 0, through: rect.width, by: 2) {
            let relativeX = x / wavelength
            let y = waterLevel + amp * sin((relativeX + phase) * 2 * .pi)
            p.addLine(to: CGPoint(x: x, y: y))
        }
        p.addLine(to: CGPoint(x: rect.width, y: rect.height))
        p.addLine(to: CGPoint(x: 0, y: rect.height))
        p.closeSubpath()
        return p
    }
}

// MARK: - Ticket-Ring (auf weißem Hero gut sichtbar)

struct TicketRing: View {
    let progress: Double
    let isPaidOff: Bool
    private let segments = 44

    private var grad: AngularGradient { isPaidOff ? Gradients.ringSuccess : Gradients.ring }

    var body: some View {
        ZStack {
            ForEach(0..<segments, id: \.self) { i in
                let active = Double(i) / Double(segments) <= progress
                Capsule()
                    .fill(active ? AnyShapeStyle(Color.white) : AnyShapeStyle(Color.white.opacity(0.3)))
                    .frame(width: 3, height: 11)
                    .offset(y: -96)
                    .rotationEffect(.degrees(Double(i) / Double(segments) * 360))
            }
            Circle().stroke(.white.opacity(0.25), lineWidth: 16).frame(width: 152, height: 152)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(.white, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 152, height: 152)
                .animation(.easeInOut(duration: 0.7), value: progress)
            if progress > 0.01 && progress < 1 {
                Image(systemName: "mountain.2.fill")
                    .font(.system(size: 14)).foregroundStyle(Palette.blue)
                    .padding(5).background(Circle().fill(.white))
                    .offset(y: -76)
                    .rotationEffect(.degrees(progress * 360))
                    .animation(.easeInOut(duration: 0.7), value: progress)
            }
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(Int(progress * 100))")
                        .font(.system(size: 50, weight: .heavy, design: .rounded))
                        .contentTransition(.numericText())
                    Text("%").font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.8))
                }
                .foregroundStyle(.white)
                Text("amortized_label").font(.subheadline).foregroundStyle(.white.opacity(0.85))
            }
        }
    }
}

// MARK: - Bunte Kachel

struct ColorTile: View {
    let title: LocalizedStringKey
    let value: String
    let icon: String
    let gradient: LinearGradient
    var accent: Color = .blue

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: icon).font(.title2).foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.8))
            }
            Spacer()
            Text(value).font(.system(size: 30, design: .rounded).weight(.heavy))
                .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5)
                .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.95))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .frame(height: 130)
        .background(gradient, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(.white.opacity(0.25), lineWidth: 1)
        )
        .shadow(color: accent.opacity(0.35), radius: 14, x: 0, y: 8)
    }
}

// MARK: - Formatter

enum CurrencyFmt {
    static func string(_ v: Double, fractionDigits: Int = 0) -> String {
        let f = NumberFormatter()
        f.numberStyle = .currency; f.currencyCode = "EUR"; f.maximumFractionDigits = fractionDigits
        return f.string(from: NSNumber(value: v)) ?? "€0"
    }
}
