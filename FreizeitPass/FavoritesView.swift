import SwiftUI
import SwiftData

/// All favorites, independent of the browsing screen's summer/winter selection.
struct FavoritesView: View {
    @Environment(\.modelContext) private var context
    @EnvironmentObject var location: LocationManager
    @Query(sort: \Facility.name) private var facilities: [Facility]
    @State private var search = ""
    @State private var sortByDistance = false

    private var favorites: [Facility] { facilities.filter { $0.isFavorite } }
    private var visible: [Facility] {
        let list = favorites.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
        guard sortByDistance, location.current != nil else { return list }
        return list.sorted {
            let a = location.distanceKm(to: $0.latitude, $0.longitude) ?? .greatestFiniteMagnitude
            let b = location.distanceKm(to: $1.latitude, $1.longitude) ?? .greatestFiniteMagnitude
            return a == b ? $0.name.localizedStandardCompare($1.name) == .orderedAscending : a < b
        }
    }

    var body: some View {
        List {
            if favorites.isEmpty {
                ContentUnavailableView("favorites_empty", systemImage: "heart",
                                       description: Text("favorites_empty_hint"))
            } else {
                if location.current != nil {
                    Toggle(isOn: $sortByDistance) {
                        Label("sort_by_distance", systemImage: "location.fill")
                    }
                }
                if visible.isEmpty {
                    ContentUnavailableView.search(text: search)
                }
                ForEach(visible) { facility in
                    NavigationLink { FacilityDetailView(facility: facility) } label: {
                        FacilityRow(facility: facility)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button {
                            facility.isFavorite = false
                            try? context.save()
                        } label: { Label("favorite_remove", systemImage: "heart.slash") }
                        .tint(.pink)
                    }
                }
            }
        }
        .navigationTitle("favorites_title")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: Text("search_facility"))
        .scrollContentBackground(.hidden)
        .background(AppBackground())
    }
}
