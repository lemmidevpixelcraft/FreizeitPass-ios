//
//  FacilityListView.swift
//  FreizeitPass
//

import SwiftUI
import SwiftData

struct FacilityListView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.theme) var theme
    @EnvironmentObject var location: LocationManager
    @EnvironmentObject var settings: AppSettings
    @Query(sort: \Facility.name) private var facilities: [Facility]
    @State private var search = ""
    @State private var offsets: IndexSet?
    @State private var showDeleteConfirm = false
    @State private var filter: Category? = nil
    @State private var showingAdd = false
    @State private var showingFavorites = false
    @State private var sortByDistance = false
    @AppStorage("hideAddHint") private var hideAddHint = false
    @State private var geocoding = false
    @State private var geoRemaining = 0

    private var missingCoords: Int {
        facilities.filter { !$0.hasCoordinates && !$0.address.isEmpty }.count
    }

    private func runGeocoding() async {
        geocoding = true
        geoRemaining = missingCoords
        await GeoCoder.fillMissing(in: facilities, context: context) { done, total, _, _ in
            geoRemaining = total - done
        }
        geocoding = false
    }

    private var processed: [Facility] {
        var list = facilities.filter { f in
            f.matches(filter: settings.seasonFilter) &&
            (filter == nil || f.category == filter) &&
            (search.isEmpty || f.name.localizedCaseInsensitiveContains(search))
        }
        if sortByDistance, location.current != nil {
            list.sort { a, b in
                let da = location.distanceKm(to: a.latitude, a.longitude) ?? .greatestFiniteMagnitude
                let db = location.distanceKm(to: b.latitude, b.longitude) ?? .greatestFiniteMagnitude
                return da < db
            }
        }
        return list
    }

    var body: some View {
        NavigationStack {
            List {
                favoritesCard
                    .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 10, trailing: 12))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)

                // Saison-Umschalter
                Picker("", selection: $settings.seasonFilter) {
                    Text("season_all").tag("all")
                    Text("season_summer").tag("summer")
                    Text("season_winter").tag("winter")
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
                .listRowBackground(Color.clear)

                // Geocoding-Hinweis solange Koordinaten fehlen
                if missingCoords > 0 {
                    Button {
                        Task { await runGeocoding() }
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle().fill(theme.heroRich).frame(width: 40, height: 40)
                                if geocoding { ProgressView().tint(.white) }
                                else { Image(systemName: "mappin.slash").foregroundStyle(.white) }
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text("map_geocoding_title").font(.subheadline.weight(.semibold))
                                Text(geocoding
                                     ? String(format: NSLocalizedString("map_geocoding_running %d", comment: ""), geoRemaining)
                                     : String(format: NSLocalizedString("list_geocoding_body %d", comment: ""), missingCoords))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if !geocoding { Image(systemName: "arrow.right.circle.fill").foregroundStyle(theme.c2) }
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(geocoding)
                    .listRowBackground(theme.c1.opacity(0.08))
                }

                // Hinweis-Karte (dismissbar) – schöner gestaltet
                if !hideAddHint {
                    HStack(spacing: 14) {
                        ZStack {
                            Circle().fill(theme.hero).frame(width: 44, height: 44)
                            Image(systemName: "plus.bubble.fill").foregroundStyle(.white)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text("add_hint_title").font(.subheadline.weight(.semibold))
                            Text("add_hint_body").font(.caption).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 4)
                        Button {
                            withAnimation { hideAddHint = true }
                        } label: {
                            Image(systemName: "xmark").font(.caption.weight(.bold))
                                .foregroundStyle(.secondary).padding(6)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(theme.c1.opacity(0.10))
                    )
                    .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                    .listRowBackground(Color.clear)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        Chip(title: "filter_all", active: filter == nil) { filter = nil }
                        ForEach(Category.allCases) { c in
                            Chip(title: LocalizedStringKey(c.rawValue), active: filter == c) { filter = c }
                        }
                    }.padding(.vertical, 4)
                }
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)

                if location.current == nil {
                    Button { location.request() } label: {
                        Label("enable_distance", systemImage: "location.circle.fill")
                    }.listRowBackground(Color.clear)
                } else {
                    Toggle(isOn: $sortByDistance) {
                        Label("sort_by_distance", systemImage: "location.fill")
                    }.listRowBackground(Color.clear)
                }

                ForEach(Array(processed.enumerated()), id: \.element.persistentModelID) { index, f in
                    NavigationLink(value: f) { FacilityRow(facility: f) }
                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                            Button {
                                f.isFavorite.toggle(); try? context.save()
                            } label: {
                                Label(f.isFavorite ? "favorite_remove" : "favorite_add",
                                      systemImage: f.isFavorite ? "heart.slash" : "heart.fill")
                            }.tint(.pink)
                        }
                    // Dezente Anzeige alle paar Einträge (entfällt bei Pro)
                    if AdPlacement.showsAd(after: index, total: processed.count) {
                        InlineAdRow(slot: .facilities, position: index)
                    }
                }
                .onDelete { offsets = $0; showDeleteConfirm = true }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .searchable(text: $search, prompt: Text("search_facility"))
            .navigationTitle("nav_facilities")
            .navigationDestination(for: Facility.self) { FacilityDetailView(facility: $0) }
            .navigationDestination(isPresented: $showingFavorites) { FavoritesView() }
            // Alert statt confirmationDialog: zeigt zuverlässig BEIDE Knöpfe.
            // Beim confirmationDialog blendet iOS „Abbrechen" je nach
            // Darstellungsart aus – bei einer Löschaktion zu riskant.
            .alert("facility_delete_title", isPresented: $showDeleteConfirm) {
                Button("cancel", role: .cancel) { offsets = nil }
                Button("facility_delete_confirm", role: .destructive) { performDelete() }
            } message: {
                Text(String(format: NSLocalizedString("facility_delete_msg %@", comment: ""), deleteNames))
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingAdd = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showingAdd) { EditFacilityView() }
        }
    }

    private var favoritesCard: some View {
        Button { showingFavorites = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.pink)
                    .frame(width: 36, height: 36)
                    .background(Color.pink.opacity(0.12), in: Circle())

                Text("favorites_title")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 8)

                Text("\(facilities.filter { $0.isFavorite }.count)")
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Color.pink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.pink.opacity(0.10), in: Capsule())

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.pink.opacity(0.16), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private func performDelete() {
        guard let offsets else { return }
        for i in offsets { context.delete(processed[i]) }
        try? context.save()
        self.offsets = nil
    }

    /// Namen der betroffenen Einrichtungen für den Dialog
    private var deleteNames: String {
        guard let offsets else { return "" }
        return offsets.map { processed[$0].name }.joined(separator: ", ")
    }
}

struct FacilityRow: View {
    @Environment(\.theme) var theme
    @EnvironmentObject var location: LocationManager
    @EnvironmentObject var settings: AppSettings
    let facility: Facility

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(CategoryColor.color(facility.categoryRaw, theme: theme))
                    .frame(width: 42, height: 42)
                Image(systemName: facility.category.symbol).foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(facility.name).font(.headline).lineLimit(1)
                        .strikethrough(facility.hasReachedLimit, color: .secondary)
                    if facility.isFavorite {
                        Image(systemName: "heart.fill").font(.caption).foregroundStyle(.pink)
                            .accessibilityLabel(Text("favorite_marked"))
                    }
                    if facility.hasReachedLimit {
                        Text("limit_used_up").font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background(Color.orange.opacity(0.18), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                }
                HStack(spacing: 8) {
                    Text(LocalizedStringKey(facility.category.rawValue))
                    if let km = location.distanceKm(to: facility.latitude, facility.longitude),
                       facility.hasCoordinates {
                        Label(LocationManager.formatKm(km), systemImage: "location.fill")
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
                if !facility.limitSummary.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(facility.limitSummary, id: \.self) { s in
                            Text(s).font(.caption2.weight(.medium))
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background((facility.hasReachedLimit ? theme.warn : theme.c2).opacity(0.18), in: Capsule())
                                .foregroundStyle(facility.hasReachedLimit ? theme.warn : theme.c2)
                        }
                    }
                }
            }
            Spacer()
            if facility.totalSaved > 0 {
                Text("€\(Int(facility.totalSaved))").font(.subheadline.bold()).foregroundStyle(theme.success)
            }
        }
        .padding(.vertical, 4)
        .opacity(facility.hasReachedLimit ? 0.6 : 1.0)
    }
}

struct Chip: View {
    @Environment(\.theme) var theme
    let title: LocalizedStringKey
    let active: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.caption.weight(.semibold))
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(active ? AnyShapeStyle(theme.hero) : AnyShapeStyle(Color.gray.opacity(0.15)), in: Capsule())
                .foregroundStyle(active ? .white : .primary)
        }.buttonStyle(.plain)
    }
}
