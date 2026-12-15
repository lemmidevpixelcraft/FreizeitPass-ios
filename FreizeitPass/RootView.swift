//
//  RootView.swift
//  FreizeitPass
//

import SwiftUI
import Combine
import SwiftData
import CoreData

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context
    @EnvironmentObject var settings: AppSettings
    @StateObject private var location = LocationManager()
    @StateObject private var updater = UpdateChecker()
    @StateObject private var store = Store()
    @Query private var trips: [Trip]
    @AppStorage("didShowWelcome") private var didShowWelcome = false
    @State private var showWelcome = false

    var body: some View {
        TabView {
            DashboardView()
                .tabItem { Label("tab_overview", systemImage: "chart.pie.fill") }
            FacilityListView()
                .tabItem { Label("tab_list", systemImage: "list.bullet") }
            MapTabView()
                .tabItem { Label("tab_map", systemImage: "map.fill") }
            BonusPartnersView()
                .tabItem { Label("tab_discounts", systemImage: "tag.fill") }
            MoreView()
                .tabItem { Label("tab_more", systemImage: "gearshape.fill") }
        }
        .environmentObject(location)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { settings.refreshSeason(); refreshMorningTip() }
        }
        .onChange(of: trips.map { $0.date }) { _, _ in refreshMorningTip() }
        .onAppear {
            SeedData.loadIfNeeded(context)
            // Umbenannte/ersetzte Alt-Einträge einmalig entfernen, dann Doppelte zusammenführen
            DataMaintenance.removeObsoleteSeedEntries(
                context,
                currentNames: SeedData.currentNames,
                seedVersion: SeedData.seedVersion)
            DataMaintenance.deduplicate(context)
            refreshMorningTip()
            if !didShowWelcome { showWelcome = true }
        }
        .task { await updater.check() }
        // Werbung/Einwilligung erst starten, wenn die Willkommensseite weg ist.
        // Sonst legt sich Googles Formular über die Vorstellung der App – der
        // erste Eindruck wäre dann eine Datenschutzabfrage.
        .task(id: showWelcome) {
            guard !showWelcome, !settings.isPro else { return }
            AdsManager.shared.start()
        }
        .task {
            // Pro-Status mit den echten StoreKit-Ansprüchen abgleichen (löscht
            // hängengebliebene Test-/Altkäufe) und auf Änderungen hören.
            await store.loadProducts()
            await store.refreshEntitlements(settings: settings)
            store.startTransactionListener(settings: settings)
        }
        .task {
            // Beim Start leise nach neuen Daten suchen (ohne Popup).
            await RemoteData.checkForUpdates(context)
        }
        .sheet(isPresented: $updater.updateAvailable) {
            UpdateSheet(version: updater.storeVersion, notes: updater.releaseNotes, urlString: updater.trackURL)
        }
        .sheet(isPresented: $showWelcome) {
            WelcomeView { didShowWelcome = true }
        }
        // CloudKit liefert Daten verzögert nach. Nach jedem Import prüfen,
        // ob dadurch Doppelte entstanden sind, und diese zusammenführen.
        .onReceive(NotificationCenter.default.publisher(
            for: .NSPersistentStoreRemoteChange).debounce(for: .seconds(2), scheduler: RunLoop.main)) { _ in
            DataMaintenance.deduplicate(context)
        }
    }

    // Plant den Morgen-Tipp neu und berücksichtigt einen heutigen Ausflug
    private func refreshMorningTip() {
        guard settings.morningTipEnabled else { return }
        let todayTrip = trips.first { $0.isToday }
        NotificationManager.scheduleMorningTip(
            hour: settings.morningTipHour, minute: settings.morningTipMinute,
            hasTripToday: todayTrip != nil, tripName: todayTrip?.facilityName)
    }
}
