//
//  MapTabView.swift
//  FreizeitPass
//

import SwiftUI
import SwiftData
import MapKit

private struct BonusMapPin: Identifiable {
    let partner: BonusPartner
    let location: BonusLocation
    var id: String { partner.id + "/" + location.id }
    var title: String { partner.resolvedLocations.count > 1 ? location.name : partner.name }
}

struct MapTabView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var location: LocationManager
    @Environment(\.theme) var theme
    @Environment(\.modelContext) private var context
    @Query private var facilities: [Facility]
    @StateObject private var bonusStore = BonusStore.shared
    @AppStorage("mapFavoritesOnly") private var favoritesOnly = false
    @AppStorage("mapDestinationScope") private var destinationScope = "facilities"
    private enum Destination: Hashable, Identifiable {
        case facility(Facility)
        case bonus(String, String)
        var id: String {
            switch self {
            case .facility(let facility): return "facility-" + String(describing: facility.persistentModelID)
            case .bonus(let name, let locationID): return "bonus-" + name + "/" + locationID
            }
        }
    }
    @State private var selected: Destination?
    @State private var localStyle: String?
    @State private var mapID = UUID()
    @State private var camera: MapCameraPosition = .automatic
    @State private var pendingCenterOnUser = false
    @State private var geocoding = false
    @State private var geoRemaining = 0

    private let tirol = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 47.25, longitude: 11.4),
        span: MKCoordinateSpan(latitudeDelta: 0.9, longitudeDelta: 1.2))

    private var styleKey: String { localStyle ?? settings.mapStyleRaw }
    private var mapStyle: MapStyle {
        switch styleKey {
        case "hybrid": return .hybrid(elevation: .realistic)
        case "satellite": return .imagery(elevation: .realistic)
        default: return .standard(elevation: .realistic)
        }
    }

    // Aktive Kategorie-Filter (leer = alle anzeigen)
    @State private var activeCategories: Set<String> = []

    // Kategorien, die in den Daten tatsächlich vorkommen
    private var presentCategories: [Category] {
        let raws = Set(facilities.filter { $0.hasCoordinates }.map { $0.categoryRaw })
        return Category.allCases.filter { raws.contains($0.rawValue) }
    }

    private var visible: [Facility] {
        guard destinationScope != "bonus" else { return [] }
        return facilities.filter {
            $0.hasCoordinates
            && (!favoritesOnly || $0.isFavorite)
            && $0.matches(filter: settings.seasonFilter)
            && (activeCategories.isEmpty || activeCategories.contains($0.categoryRaw))
        }
    }

    private var visibleBonus: [BonusMapPin] {
        guard destinationScope != "facilities" else { return [] }
        return bonusStore.partners.filter {
            !favoritesOnly || settings.isBonusFavorite($0.name)
        }.flatMap { partner in
            partner.mapLocations.map { BonusMapPin(partner: partner, location: $0) }
        }
    }

    private var missingBonusLocations: Int {
        guard destinationScope != "facilities" else { return 0 }
        return bonusStore.partners.filter {
            $0.hasUnmappedLocations && (!favoritesOnly || settings.isBonusFavorite($0.name))
        }.count
    }

    // Verteilt Einrichtungen, die exakt auf derselben Position liegen, leicht im Kreis,
    // damit alle Marker einzeln antippbar sind (z.B. Sauna + Hallenbad gleiche Adresse).
    private func displayCoordinate(for facility: Facility, in list: [Facility]) -> CLLocationCoordinate2D {
        let samePlace = list.filter {
            abs($0.latitude - facility.latitude) < 0.00005 &&
            abs($0.longitude - facility.longitude) < 0.00005
        }
        let bonusCount = visibleBonus.filter {
            guard let coordinate = $0.location.coordinate else { return false }
            return abs(coordinate.latitude - facility.latitude) < 0.00005
                && abs(coordinate.longitude - facility.longitude) < 0.00005
        }.count
        let total = samePlace.count + bonusCount
        guard total > 1,
              let idx = samePlace.firstIndex(where: { $0.persistentModelID == facility.persistentModelID })
        else { return facility.coordinate }
        // kleiner Radius (~25 m), kreisförmig verteilt
        let radius = 0.00025
        let angle = (2 * Double.pi / Double(total)) * Double(idx)
        return CLLocationCoordinate2D(
            latitude: facility.latitude + radius * cos(angle),
            longitude: facility.longitude + radius * sin(angle))
    }
    private var missingCoords: Int {
        facilities.filter { !$0.hasCoordinates && !$0.address.isEmpty }.count
    }

    var body: some View {
        NavigationStack {
            Map(position: $camera, selection: $selected) {
                ForEach(visible) { f in
                    Marker(f.name, systemImage: f.category.symbol, coordinate: displayCoordinate(for: f, in: visible))
                        .tint(CategoryColor.color(f.categoryRaw, theme: theme))
                        .tag(Destination.facility(f))
                }
                ForEach(visibleBonus) { pin in
                    if pin.location.coordinate != nil {
                        Marker(pin.title,
                               systemImage: settings.isBonusFavorite(pin.partner.name) ? "heart.fill" : "tag.fill",
                               coordinate: bonusDisplayCoordinate(for: pin))
                            .tint(Color.pink)
                            .tag(Destination.bonus(pin.partner.name, pin.location.id))
                    }
                }
                UserAnnotation()
            }
            .id(mapID)   // erzwingt sauberen Aufbau beim ersten Erscheinen
            .mapStyle(mapStyle)
            .mapControls { MapUserLocationButton(); MapCompass(); MapScaleView() }
            .overlay(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: 12) {
                    favoritesFilterButton
                    Spacer(minLength: 0)
                    myLocationButton
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .overlay(alignment: .top) {
                mapFilters.padding(.horizontal).padding(.top, 8)
            }
            .navigationTitle("nav_map")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("map_style", selection: Binding(get: { styleKey }, set: { localStyle = $0 })) {
                            Label("map_standard", systemImage: "map").tag("standard")
                            Label("map_hybrid", systemImage: "map.fill").tag("hybrid")
                            Label("map_satellite", systemImage: "globe.americas.fill").tag("satellite")
                        }
                    } label: { Image(systemName: "square.3.layers.3d") }
                }
            }
            .sheet(item: $selected) { destination in
                NavigationStack {
                    destinationDetail(destination)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) { Button("done") { selected = nil } }
                        }
                }
                .presentationDetents([.medium, .large])
            }
            .onChange(of: destinationScope) { _, _ in selected = nil }
            .onChange(of: location.current) { _, newValue in
                guard pendingCenterOnUser, let coord = newValue?.coordinate else { return }
                pendingCenterOnUser = false
                withAnimation(.easeInOut(duration: 0.6)) {
                    camera = .region(MKCoordinateRegion(
                        center: coord,
                        span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)))
                }
            }
            .onAppear {
                if location.current == nil { location.request() }
                // Karte initial auf Tirol zentrieren
                camera = .region(tirol)
                // Nach kurzer Zeit die Kamera minimal "anstupsen", damit MapKit die
                // Marker rendert (behebt die leere Karte beim Start ohne Nutzer-Touch).
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    var nudged = tirol
                    nudged.span = MKCoordinateSpan(
                        latitudeDelta: tirol.span.latitudeDelta * 0.999,
                        longitudeDelta: tirol.span.longitudeDelta * 0.999)
                    withAnimation(.easeInOut(duration: 0.25)) {
                        camera = .region(nudged)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func destinationDetail(_ destination: Destination) -> some View {
        switch destination {
        case .facility(let facility): FacilityDetailView(facility: facility)
        case .bonus(let name, let locationID):
            if let partner = bonusStore.partners.first(where: { $0.name == name }) {
                BonusDetailView(partner: partner, initialLocationID: locationID)
            } else {
                ContentUnavailableView("bonus_no_results", systemImage: "tag")
            }
        }
    }

    private var mapFilters: some View {
        VStack(spacing: 8) {
            Picker("map_destination_scope", selection: $destinationScope) {
                Text("nav_facilities").tag("facilities")
                Text("map_bonus_partners").tag("bonus")
                Text("filter_all").tag("all")
            }
            .pickerStyle(.segmented).padding(8)
            .background(.ultraThinMaterial, in: Capsule())
            if destinationScope != "bonus" {
                Picker("season_filter", selection: $settings.seasonFilter) {
                    Text("season_all").tag("all")
                    Text("season_summer").tag("summer")
                    Text("season_winter").tag("winter")
                }
                .pickerStyle(.segmented).padding(8)
                .background(.ultraThinMaterial, in: Capsule())
            }
            if destinationScope != "bonus" { categoryFilterBar }
            if visible.isEmpty && visibleBonus.isEmpty {
                Text(favoritesOnly ? "map_no_favorite_results" : "map_no_destination_results")
                    .font(.caption).multilineTextAlignment(.center)
                    .padding(10).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
            if missingBonusLocations > 0 {
                Text(String(format: NSLocalizedString("map_bonus_without_location %d", comment: ""), missingBonusLocations))
                    .font(.caption2).padding(8)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
            }
            if destinationScope != "bonus" && missingCoords > 0 { geocodingButton }
        }
    }

    private var favoritesFilterButton: some View {
        Button { favoritesOnly.toggle() } label: {
            HStack(spacing: 6) {
                Image(systemName: favoritesOnly ? "heart.fill" : "heart")
                    .foregroundStyle(favoritesOnly ? Color.white : Color.red)
                Text("favorites_only")
                    .fixedSize(horizontal: false, vertical: true)
                if favoritesOnly { Image(systemName: "checkmark").font(.caption2.weight(.bold)) }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(favoritesOnly ? Color.white : Color.primary)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(favoritesOnly ? AnyShapeStyle(Color.red) : AnyShapeStyle(.regularMaterial), in: Capsule())
            .overlay { Capsule().strokeBorder(Color.red.opacity(favoritesOnly ? 0 : 0.18), lineWidth: 1) }
            .shadow(color: Color.black.opacity(0.12), radius: 5, y: 2)
            .frame(minHeight: 44)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(favoritesOnly ? .isSelected : [])
    }

    private var geocodingButton: some View {
        Button { Task { await runGeocoding() } } label: {
            HStack(spacing: 8) {
                if geocoding {
                    ProgressView().tint(.white)
                    Text(String(format: NSLocalizedString("map_geocoding_running %d", comment: ""), geoRemaining))
                } else {
                    Image(systemName: "mappin.slash")
                    Text(String(format: NSLocalizedString("map_geocoding_hint %d", comment: ""), missingCoords))
                }
            }
            .font(.caption.weight(.medium)).padding(.horizontal, 12).padding(.vertical, 8)
            .background(theme.heroRich, in: Capsule()).foregroundStyle(.white)
        }.disabled(geocoding)
    }

    /// Separate collocated bonus markers, including sites shared with facilities.
    private func bonusDisplayCoordinate(for pin: BonusMapPin) -> CLLocationCoordinate2D {
        guard let coordinate = pin.location.coordinate else { return tirol.center }
        let nearbyBonus = visibleBonus.filter {
            guard let other = $0.location.coordinate else { return false }
            return abs(other.latitude - coordinate.latitude) < 0.00005
                && abs(other.longitude - coordinate.longitude) < 0.00005
        }.sorted { $0.id < $1.id }
        let nearbyFacilities = visible.filter {
            abs($0.latitude - coordinate.latitude) < 0.00005 && abs($0.longitude - coordinate.longitude) < 0.00005
        }
        let total = nearbyFacilities.count + nearbyBonus.count
        guard total > 1, let index = nearbyBonus.firstIndex(where: { $0.id == pin.id }) else { return coordinate }
        let angle = 2 * Double.pi * Double(nearbyFacilities.count + index) / Double(total)
        return CLLocationCoordinate2D(latitude: coordinate.latitude + 0.00025 * cos(angle),
                                      longitude: coordinate.longitude + 0.00025 * sin(angle))
    }

    // Horizontale Kategorie-Auswahl: mehrere gleichzeitig wählbar, „Alle" setzt zurück
    // Standort-Knopf unten rechts: aktualisiert und zoomt zum eigenen Standort
    private var myLocationButton: some View {
        Button {
            goToMyLocation()
        } label: {
            Image(systemName: locationSymbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(location.authorized ? theme.c2 : .secondary)
                .frame(width: 50, height: 50)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
                .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
                .rotationEffect(.degrees(location.isUpdating ? 360 : 0))
                .animation(location.isUpdating
                           ? .linear(duration: 1).repeatForever(autoreverses: false)
                           : .default,
                           value: location.isUpdating)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private var locationSymbol: String {
        if location.isUpdating { return "arrow.triangle.2.circlepath" }
        return location.authorized ? "location.fill" : "location.slash"
    }

    /// Standort neu bestimmen und sanft dorthin zoomen.
    private func goToMyLocation() {
        location.refresh()
        if let coord = location.current?.coordinate {
            withAnimation(.easeInOut(duration: 0.6)) {
                camera = .region(MKCoordinateRegion(
                    center: coord,
                    span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)))
            }
        } else {
            // Noch kein Standort: sobald er eintrifft, nachziehen
            pendingCenterOnUser = true
        }
    }

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                // Alle
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { activeCategories.removeAll() }
                } label: {
                    filterChip(title: Text("filter_all"),
                               symbol: "square.grid.2x2.fill",
                               color: theme.c2,
                               selected: activeCategories.isEmpty)
                }
                .buttonStyle(.plain)

                ForEach(presentCategories) { cat in
                    let isOn = activeCategories.contains(cat.rawValue)
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            if isOn { activeCategories.remove(cat.rawValue) }
                            else { activeCategories.insert(cat.rawValue) }
                        }
                    } label: {
                        filterChip(title: Text(LocalizedStringKey(cat.rawValue)),
                                   symbol: cat.symbol,
                                   color: CategoryColor.color(cat.rawValue, theme: theme),
                                   selected: isOn)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private func filterChip(title: Text, symbol: String, color: Color, selected: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.caption2)
            title.font(.caption.weight(.medium))
        }
        .padding(.horizontal, 11).padding(.vertical, 7)
        .background(selected ? AnyShapeStyle(color) : AnyShapeStyle(.ultraThinMaterial), in: Capsule())
        .foregroundStyle(selected ? Color.white : Color.primary)
        .overlay(
            Capsule().strokeBorder(color.opacity(selected ? 0 : 0.35), lineWidth: 1)
        )
        .contentShape(Capsule())
    }

    private func runGeocoding() async {
        geocoding = true
        geoRemaining = missingCoords
        await GeoCoder.fillMissing(in: facilities, context: context) { done, total, _, _ in
            geoRemaining = total - done
        }
        geocoding = false
        mapID = UUID()   // Karte mit neuen Pins neu aufbauen
    }
}
