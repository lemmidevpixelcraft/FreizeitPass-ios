//
//  TripCalendarView.swift
//  FreizeitPass
//
//  Ausflugskalender: geplante (kommende) und vergangene Ausflüge.
//  Export in den iOS-Kalender (EventKit) oder als .ics-Datei.
//

import SwiftUI
import SwiftData
import MapKit

struct TripCalendarView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.theme) var theme
    @EnvironmentObject var settings: AppSettings
    @Query(sort: \Trip.date, order: .forward) private var trips: [Trip]
    @Query(sort: \Visit.date, order: .reverse) private var visits: [Visit]

    @State private var icsURL: URL?
    @State private var showShare = false
    @State private var toast: String?
    @State private var selectedDate: Date?

    private var upcoming: [Trip] {
        trips.filter { !$0.isPast }.sorted { $0.date < $1.date }
    }
    private var past: [Trip] {
        trips.filter { $0.isPast }.sorted { $0.date > $1.date }
    }

    private var nextTrip: Trip? { upcoming.first }

    // Kombinierte, chronologische Historie: vergangene Ausflüge + erfasste Besuche
    private enum HistoryEntry: Identifiable {
        case trip(Trip)
        case visit(Visit)
        var id: String {
            switch self {
            case .trip(let t): return "t-\(t.persistentModelID.hashValue)"
            case .visit(let v): return "v-\(v.persistentModelID.hashValue)"
            }
        }
        var date: Date {
            switch self {
            case .trip(let t): return t.date
            case .visit(let v): return v.date
            }
        }
    }

    private var history: [HistoryEntry] {
        let pastTrips = past.map { HistoryEntry.trip($0) }
        let visitEntries = visits.map { HistoryEntry.visit($0) }
        return (pastTrips + visitEntries).sorted { $0.date > $1.date }
    }

    @State private var historyExpanded = false

    var body: some View {
        NavigationStack {
            Group {
                if trips.isEmpty && visits.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        VStack(spacing: 20) {
                            // 1) Kalender ganz oben
                            MonthCalendarView(trips: trips, visits: visits, selectedDate: $selectedDate)
                                .padding(.top, 4)

                            // Einträge des ausgewählten Tages (direkt unter dem Kalender)
                            if let day = selectedDate {
                                daySection(day)
                            }

                            // 2) Nächster geplanter Ausflug als Highlight
                            if let next = nextTrip {
                                nextTripHero(next)
                            }

                            // 3) Geplante Ausflüge (mit Kalender-/Export-Optionen)
                            if !upcoming.isEmpty {
                                sectionHeader("trips_upcoming", count: upcoming.count, icon: "calendar.badge.clock")
                                VStack(spacing: 10) {
                                    ForEach(upcoming) { trip in
                                        TripCard(trip: trip, isPast: false,
                                                 onCalendar: { await addToCalendar(trip) },
                                                 onShare: { shareICS(for: [trip]) })
                                    }
                                }
                            }

                            // 4) Kombinierte Historie (vergangene Ausflüge + Besuche), aufklappbar
                            if !history.isEmpty {
                                historySection
                            }
                        }
                        .padding()
                    }
                    .background(AppBackground())
                }
            }
            .navigationTitle("trips_title")
            .toolbar {
                if !upcoming.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button { shareICS(for: upcoming) } label: {
                                Label("trips_export_upcoming_ics", systemImage: "calendar.badge.plus")
                            }
                        } label: { Image(systemName: "square.and.arrow.up") }
                    }
                }
            }
            .sheet(isPresented: $showShare) {
                if let icsURL { ShareSheet(items: [icsURL]) }
            }
            .overlay(alignment: .bottom) {
                if let toast {
                    Text(toast).font(.subheadline.weight(.medium))
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
    }

    // Aufklappbare, kompakte Historie
    private var historySection: some View {
        VStack(spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { historyExpanded.toggle() }
            } label: {
                HStack {
                    Image(systemName: "clock.arrow.circlepath").foregroundStyle(theme.c2)
                    Text("trips_history").font(.headline).foregroundStyle(.primary)
                    Text("\(history.count)").font(.caption.weight(.semibold))
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(theme.c1.opacity(0.15), in: Capsule()).foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: historyExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(14)
                .glassCard(corner: 16)
            }
            .buttonStyle(.plain)

            if historyExpanded {
                VStack(spacing: 8) {
                    ForEach(history) { entry in
                        switch entry {
                        case .trip(let t):
                            CompactHistoryRow(kind: .trip(t))
                        case .visit(let v):
                            CompactHistoryRow(kind: .visit(v))
                        }
                    }
                }
                .transition(.opacity)
            }
        }
    }

    // Einträge (geplant + Besuche) eines ausgewählten Tages
    @ViewBuilder
    private func daySection(_ day: Date) -> some View {
        let dayTrips = trips.filter { Calendar.current.isDate($0.date, inSameDayAs: day) }
            .sorted { $0.date < $1.date }
        let dayVisits = visits.filter { Calendar.current.isDate($0.date, inSameDayAs: day) }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(day, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button { withAnimation { selectedDate = nil } } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
            }
            if dayTrips.isEmpty && dayVisits.isEmpty {
                Text("trips_day_empty").font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ForEach(dayTrips) { trip in
                    TripCard(trip: trip, isPast: trip.isPast,
                             onCalendar: { await addToCalendar(trip) },
                             onShare: { shareICS(for: [trip]) })
                }
                ForEach(dayVisits) { visit in
                    CompactHistoryRow(kind: .visit(visit))
                }
            }
        }
        .padding(.top, 4)
        .transition(.opacity)
    }

    private func nextTripHero(_ trip: Trip) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("trips_next", systemImage: "sparkles").font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                TripManagementMenu(trip: trip)
                Text(relativeDate(trip.date)).font(.caption.weight(.bold))
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(.white.opacity(0.25), in: Capsule()).foregroundStyle(.white)
            }
            HStack(spacing: 12) {
                Image(systemName: trip.category.symbol).font(.title).foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 2) {
                    Text(trip.facilityName).font(.title2.bold()).foregroundStyle(.white).lineLimit(1)
                    Text(trip.date, format: .dateTime.weekday(.wide).day().month(.wide))
                        .font(.subheadline).foregroundStyle(.white.opacity(0.9))
                }
            }
            if let code = trip.weatherCode {
                HStack(spacing: 6) {
                    Image(systemName: WeatherGlyph.symbol(for: code))
                    if let tmax = trip.weatherTempMax, let tmin = trip.weatherTempMin {
                        Text("\(Int(tmin))° – \(Int(tmax))°")
                    }
                    Text(WeatherGlyph.label(for: code))
                }
                .font(.subheadline.weight(.medium)).foregroundStyle(.white)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(.white.opacity(0.18), in: Capsule())
            }
            HStack(spacing: 10) {
                Button { Task { await addToCalendar(trip) } } label: {
                    Label("export_to_ios_calendar", systemImage: "calendar.badge.plus")
                        .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity)
                        .padding(.vertical, 10).background(.white.opacity(0.22), in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(.white)
                }
                if trip.facilityLat != 0 {
                    Button { openRoute(trip) } label: {
                        Image(systemName: "car.fill").font(.subheadline.weight(.semibold))
                            .frame(width: 46).padding(.vertical, 10)
                            .background(.white.opacity(0.22), in: RoundedRectangle(cornerRadius: 12))
                            .foregroundStyle(.white)
                    }
                }
            }
        }
        .padding(18)
        .background(theme.heroRich, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: theme.c2.opacity(0.4), radius: 16, y: 8)
    }

    private func sectionHeader(_ key: LocalizedStringKey, count: Int, icon: String) -> some View {
        HStack {
            Label(key, systemImage: icon).font(.headline)
            Spacer()
            Text("\(count)").font(.subheadline.weight(.bold)).foregroundStyle(.secondary)
        }
        .padding(.top, 4)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle().fill(theme.heroRich).frame(width: 90, height: 90)
                    .shadow(color: theme.c2.opacity(0.4), radius: 12, y: 6)
                Image(systemName: "calendar.badge.plus").font(.system(size: 40)).foregroundStyle(.white)
            }
            Text("trips_empty_title").font(.title3.bold())
            Text("trips_empty_body").font(.callout).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppBackground())
    }

    // MARK: - Aktionen

    private func addToCalendar(_ trip: Trip) async {
        let ok = await TripExport.addToCalendar(trip)
        showToast(ok ? NSLocalizedString("export_added_ok", comment: "")
                     : NSLocalizedString("export_added_fail", comment: ""))
    }

    private func shareICS(for trips: [Trip]) {
        guard let url = TripExport.makeICS(for: trips) else { return }
        icsURL = url
        showShare = true
    }

    private func openRoute(_ trip: Trip) {
        let coord = CLLocationCoordinate2D(latitude: trip.facilityLat, longitude: trip.facilityLon)
        let item = MKMapItem(placemark: MKPlacemark(coordinate: coord))
        item.name = trip.facilityName
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
    }

    private func showToast(_ msg: String) {
        withAnimation { toast = msg }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            withAnimation { toast = nil }
        }
    }

    private func relativeDate(_ date: Date) -> String {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now),
                                                   to: Calendar.current.startOfDay(for: date)).day ?? 0
        if days == 0 { return NSLocalizedString("trip_today", comment: "") }
        if days == 1 { return NSLocalizedString("trip_tomorrow", comment: "") }
        if days > 1 { return String(format: NSLocalizedString("trip_in_days %d", comment: ""), days) }
        return date.formatted(.dateTime.day().month())
    }
}

// Schöne Ausflugs-Karte mit Datum, Wetter, Aktionen
struct TripCard: View {
    @Environment(\.theme) var theme
    let trip: Trip
    var isPast: Bool = false
    let onCalendar: () async -> Void
    let onShare: () -> Void
    @State private var showRouteChooser = false

    var body: some View {
        HStack(spacing: 14) {
            dateBadge
            tripInformation
            Spacer()
            actionsMenu
        }
        .padding(14)
        .glassCard(corner: 18)
        .opacity(isPast ? 0.88 : 1)
    }

    private var dateBadgeBackground: AnyShapeStyle {
        if trip.isToday { return AnyShapeStyle(theme.heroRich) }
        return AnyShapeStyle(theme.c1.opacity(0.15))
    }

    private var dateBadge: some View {
        VStack(spacing: 0) {
            Text(trip.date, format: .dateTime.day()).font(.title2.bold())
            Text(trip.date, format: .dateTime.month(.abbreviated))
                .font(.caption2).textCase(.uppercase)
        }
        .frame(width: 52, height: 56)
        .background(dateBadgeBackground, in: RoundedRectangle(cornerRadius: 12))
        .foregroundStyle(trip.isToday ? Color.white : Color.primary)
        .opacity(isPast ? 0.7 : 1)
    }

    private var tripInformation: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: trip.category.symbol).font(.caption)
                    .foregroundStyle(CategoryColor.color(trip.categoryRaw, theme: theme))
                Text(trip.facilityName).font(.headline).lineLimit(1)
            }
            tripDetails
        }
    }

    private var tripDetails: some View {
        HStack(spacing: 8) {
            if trip.isToday {
                Text("trip_today").font(.caption2.bold())
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(theme.success.opacity(0.2), in: Capsule())
                    .foregroundStyle(theme.success)
            }
            weatherLabel
            if !trip.note.isEmpty {
                Text(trip.note).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private var weatherLabel: some View {
        if let code = trip.weatherCode {
            HStack(spacing: 3) {
                Image(systemName: WeatherGlyph.symbol(for: code))
                    .foregroundStyle(WeatherGlyph.color(for: code))
                if let temperature = trip.weatherTempMax { Text("\(Int(temperature))°") }
            }
            .font(.caption)
        }
    }

    // Explicit closure types keep optional sync/async actions outside the ViewBuilder.
    private var calendarAction: (() async -> Void)? {
        guard !isPast else { return nil }
        return onCalendar
    }

    private var shareAction: (() -> Void)? {
        guard !isPast else { return nil }
        return onShare
    }

    private var routeAction: (() -> Void)? {
        guard trip.facilityLat != 0 else { return nil }
        return { self.showRouteChooser = true }
    }

    private var actionsMenu: some View {
        TripManagementMenu(trip: trip,
                           onCalendar: calendarAction,
                           onShare: shareAction,
                           onRoute: routeAction)
            .sheet(isPresented: $showRouteChooser) {
                RouteChooserSheet(name: trip.facilityName,
                                  lat: trip.facilityLat, lon: trip.facilityLon)
            }
    }

    private func openGoogle() {
        let lat = trip.facilityLat, lon = trip.facilityLon
        if let appURL = URL(string: "comgooglemaps://?daddr=\(lat),\(lon)&directionsmode=driving"),
           UIApplication.shared.canOpenURL(appURL) {
            UIApplication.shared.open(appURL)
        } else if let webURL = URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(lat),\(lon)") {
            UIApplication.shared.open(webURL)
        }
    }
}

// Kompakte Historien-Zeile: vergangener Ausflug ODER erfasster Besuch.
// Antippen klappt Details auf (Notiz, Foto, Ersparnis, Begleitung, Wetter);
// jeder Eintrag ist bearbeitbar. Routen-App-Auswahl, aber kein iOS-Kalender.
struct CompactHistoryRow: View {
    @Environment(\.theme) var theme
    enum Kind { case trip(Trip); case visit(Visit) }
    let kind: Kind
    @State private var showRouteChooser = false
    @State private var expanded = false
    @State private var showEdit = false

    private var date: Date {
        switch kind { case .trip(let t): return t.date; case .visit(let v): return v.date }
    }
    private var name: String {
        switch kind {
        case .trip(let t): return t.facilityName
        case .visit(let v): return v.facility?.name ?? NSLocalizedString("visit_generic", comment: "")
        }
    }
    private var categoryRaw: String {
        switch kind {
        case .trip(let t): return t.categoryRaw
        case .visit(let v): return v.facility?.categoryRaw ?? ""
        }
    }
    private var symbol: String {
        switch kind {
        case .trip(let t): return t.category.symbol
        case .visit(let v): return v.facility?.category.symbol ?? "checkmark.circle"
        }
    }
    private var weatherCode: Int? {
        switch kind { case .trip(let t): return t.weatherCode; case .visit(let v): return v.weatherCode }
    }
    private var weatherTemp: Double? {
        switch kind { case .trip(let t): return t.weatherTempMax; case .visit(let v): return v.weatherTempMax }
    }
    private var weatherTempMin: Double? {
        switch kind { case .trip(let t): return t.weatherTempMin; case .visit(let v): return v.weatherTempMin }
    }
    private var weatherPrecip: Double? {
        switch kind { case .trip(let t): return t.weatherPrecip; case .visit(let v): return v.weatherPrecip }
    }
    private var isVisit: Bool { if case .visit = kind { return true }; return false }
    private var coord: (Double, Double)? {
        switch kind {
        case .trip(let t): return t.facilityLat != 0 ? (t.facilityLat, t.facilityLon) : nil
        case .visit(let v):
            guard let f = v.facility, f.latitude != 0 else { return nil }
            return (f.latitude, f.longitude)
        }
    }
    private var savedAmount: Double? {
        if case .visit(let v) = kind, v.savedAmount > 0 { return v.savedAmount }
        return nil
    }
    private var note: String {
        switch kind {
        case .trip(let t): return t.note
        case .visit(let v): return v.companions   // bei Besuchen: „mit wem"
        }
    }
    private var photoData: Data? {
        if case .visit(let v) = kind { return v.photoData }
        return nil
    }

    var body: some View {
        VStack(spacing: 0) {
            // Kopfzeile (immer sichtbar)
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
            } label: {
                headerRow
            }
            .buttonStyle(.plain)

            // Details (aufgeklappt)
            if expanded {
                detailBlock
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .glassCard(corner: 14)
        .sheet(isPresented: $showEdit) { editSheet }
        .sheet(isPresented: $showRouteChooser) {
            if let (lat, lon) = coord {
                RouteChooserSheet(name: name, lat: lat, lon: lon)
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text(date, format: .dateTime.day()).font(.headline)
                Text(date, format: .dateTime.month(.abbreviated)).font(.caption2).textCase(.uppercase)
            }
            .frame(width: 44, height: 46)
            .background(theme.c1.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            .foregroundStyle(.secondary)

            Image(systemName: symbol).font(.subheadline)
                .foregroundStyle(CategoryColor.color(categoryRaw, theme: theme))
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.subheadline.weight(.medium)).lineLimit(1)
                Text(String(format: NSLocalizedString("ticket_season %@", comment: ""),
                            SeasonManager.label(for: SeasonManager.seasonStart(containing: date))))
                    .font(.caption2).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    if isVisit {
                        Label("visit_logged", systemImage: "checkmark.seal.fill")
                            .font(.caption2).foregroundStyle(theme.success)
                    } else {
                        Label("trip_planned_past", systemImage: "calendar")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    if let code = weatherCode {
                        HStack(spacing: 2) {
                            Image(systemName: WeatherGlyph.symbol(for: code))
                                .foregroundStyle(WeatherGlyph.color(for: code))
                            if let t = weatherTemp { Text("\(Int(t))°") }
                        }.font(.caption2)
                    }
                    if let saved = savedAmount {
                        Text("€\(Int(saved))").font(.caption2).foregroundStyle(.secondary)
                    }
                    // Indikatoren für vorhandene Details
                    if photoData != nil { Image(systemName: "photo").font(.caption2).foregroundStyle(.tertiary) }
                    if !note.isEmpty { Image(systemName: "text.alignleft").font(.caption2).foregroundStyle(.tertiary) }
                }
            }
            Spacer()
            Image(systemName: expanded ? "chevron.up" : "chevron.down")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    private var detailBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider().padding(.vertical, 4)

            if let data = photoData, let img = UIImage(data: data) {
                Image(uiImage: img).resizable().scaledToFill()
                    .frame(maxWidth: .infinity).frame(height: 150)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            if !note.isEmpty {
                Label {
                    Text(note).font(.caption)
                } icon: {
                    Image(systemName: isVisit ? "person.2.fill" : "text.alignleft")
                        .foregroundStyle(theme.c2)
                }
            }
            if let saved = savedAmount {
                Label("€\(String(format: "%.2f", saved))", systemImage: "eurosign.circle.fill")
                    .font(.caption).foregroundStyle(theme.success)
            }
            if let code = weatherCode {
                WeatherDetailView(code: code,
                                  tempMax: weatherTemp,
                                  tempMin: weatherTempMin,
                                  precipitation: weatherPrecip)
            }

            // Aktionen
            HStack(spacing: 10) {
                Button { showEdit = true } label: {
                    Label("edit", systemImage: "pencil").font(.caption.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(theme.c1.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)

                if coord != nil {
                    Button { showRouteChooser = true } label: {
                        Label("route_there", systemImage: "car.fill").font(.caption.weight(.semibold))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(theme.c1.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                if case .trip(let trip) = kind { TripManagementMenu(trip: trip) }
                Spacer()
            }
            .padding(.top, 2)
        }
        .padding(.top, 2)
    }

    @ViewBuilder
    private var editSheet: some View {
        switch kind {
        case .visit(let v): VisitEditView(visit: v)
        case .trip(let t): TripEditView(trip: t)
        }
    }

    private func openApple() {
        guard let (lat, lon) = coord else { return }
        let item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon)))
        item.name = name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
    }
    private func openGoogle() {
        guard let (lat, lon) = coord else { return }
        if let appURL = URL(string: "comgooglemaps://?daddr=\(lat),\(lon)&directionsmode=driving"),
           UIApplication.shared.canOpenURL(appURL) {
            UIApplication.shared.open(appURL)
        } else if let webURL = URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(lat),\(lon)") {
            UIApplication.shared.open(webURL)
        }
    }
}
