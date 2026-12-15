//
//  FreizeitPassApp.swift
//  FreizeitPass
//

import SwiftUI
import SwiftData

@main
struct FreizeitPassApp: App {
    @StateObject private var settings = AppSettings()
    @State private var showSplash = true

    let container: ModelContainer = {
        let schema = Schema([Facility.self, Visit.self, Trip.self, FacilityTariff.self, TicketProfile.self, BonusVisit.self])
        let cloudConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false, cloudKitDatabase: .automatic)
        if let c = try? ModelContainer(for: schema, configurations: [cloudConfig]) { return c }
        let localConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false, cloudKitDatabase: .none)
        if let c = try? ModelContainer(for: schema, configurations: [localConfig]) { return c }
        let memConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try! ModelContainer(for: schema, configurations: [memConfig])
    }()

    var body: some Scene {
        WindowGroup {
            ThemeProvider {
                ZStack {
                    RootView()
                    if showSplash {
                        SplashView { withAnimation { showSplash = false } }
                            .transition(.opacity)
                            .zIndex(1)
                    }
                }
            }
            .environmentObject(settings)
            .preferredColorScheme(settings.colorScheme)
        }
        .modelContainer(container)
    }
}
