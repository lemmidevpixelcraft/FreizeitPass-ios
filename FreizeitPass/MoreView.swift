//
//  MoreView.swift
//  FreizeitPass
//
//  Komplett ohne Tastatur und ohne Gesture-Modifier (löst tote Links/Picker).
//  Ticketpreis wird über den anklickbaren Tarif-Picker gewählt.
//

import SwiftUI
import StoreKit
import SwiftData
import UserNotifications
import UIKit
internal import CoreLocation

struct MoreView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var location: LocationManager
    @Environment(\.theme) var theme
    @Environment(\.modelContext) private var modelContext
    @Query private var trips: [Trip]
    @State private var showRefreshConfirm = false
    @State private var remoteChecking = false
    @State private var lastReport: RemoteData.ChangeReport?
    @State private var showReport = false
    @State private var noUpdateFound = false
    @State private var pendingPeek: RemoteData.PeekResult?
    @State private var showUpdateConfirm = false
    @StateObject private var store = Store()
    @State private var showLanguageNote = false
    @State private var showPaywall = false
    @State private var paywallFeature: ProFeature = .general
    @State private var notifPermissionStatus: UNAuthorizationStatus = .notDetermined

    var body: some View {
        NavigationStack {
            Form {
                // Hilfe – ganz oben, damit sie sofort auffällt
                Section {
                    NavigationLink { HelpView() } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "questionmark.circle.fill")
                                .font(.title2)
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(theme.heroRich, in: RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("help_nav_title").font(.headline)
                                Text("help_entry_sub").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                }

                // Profil
                Section("profile_section") {
                    HStack {
                        Label("your_name", systemImage: "person.fill")
                        Spacer()
                        TextField("name_placeholder", text: $settings.userName)
                            .multilineTextAlignment(.trailing).frame(maxWidth: 180)
                    }
                    NavigationLink {
                        TicketProfilesView()
                    } label: {
                        Label("profiles_link", systemImage: "person.2.fill")
                    }
                }

                // Design
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            ForEach(Themes.all) { t in
                                let locked = !Pro.themeAllowed(t.id, isPro: settings.isPro)
                                ThemeSwatch(theme: t, selected: settings.themeId == t.id, locked: locked)
                                    .onTapGesture {
                                        if locked {
                                            paywallFeature = .themes; showPaywall = true
                                        } else {
                                            withAnimation { settings.themeId = t.id }
                                        }
                                    }
                            }
                        }.padding(.vertical, 4)
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                } header: { Text("theme_section") } footer: {
                    if !settings.isPro { Text("theme_pro_hint") }
                }

                // Erscheinungsbild
                Section("appearance_section") {
                    Picker("appearance", selection: $settings.appearance) {
                        Text("appearance_system").tag("system")
                        Text("appearance_light").tag("light")
                        Text("appearance_dark").tag("dark")
                    }.pickerStyle(.segmented)
                }

                // Saison
                Section {
                    Picker("season_filter", selection: $settings.seasonFilter) {
                        Text("season_all").tag("all")
                        Text("season_summer").tag("summer")
                        Text("season_winter").tag("winter")
                    }.pickerStyle(.segmented)
                    DatePicker("season_start", selection: Binding(
                        get: { settings.seasonStart }, set: { settings.seasonStart = $0 }),
                        displayedComponents: .date)
                } header: { Text("season_section") } footer: { Text("season_start_help") }

                // Benachrichtigungen (Pro)
                Section {
                    // Ausflugs-Erinnerung
                    Toggle(isOn: tripReminderBinding) {
                        HStack {
                            Label("notif_trip_enable", systemImage: "calendar.badge.clock")
                            if !settings.isPro { Spacer(); ProBadge() }
                        }
                    }
                    if settings.tripRemindersEnabled && settings.isPro {
                        DatePicker("notif_trip_time", selection: tripTimeBinding, displayedComponents: .hourAndMinute)
                    }

                    // Morgen-Tipp (kostenlos – motiviert zur täglichen Nutzung)
                    Toggle(isOn: morningTipBinding) {
                        Label("notif_morning_enable", systemImage: "sun.max.fill")
                    }
                    if settings.morningTipEnabled {
                        DatePicker("notif_morning_time", selection: morningTimeBinding, displayedComponents: .hourAndMinute)
                    }
                } header: { Text("notif_section") } footer: { Text("notif_help") }

                // Berechtigungen (Standort + Benachrichtigungen)
                Section {
                    PermissionRow(
                        icon: "bell.fill", title: "perm_notifications",
                        status: notifPermissionStatus == .denied ? .denied :
                                (notifPermissionStatus == .notDetermined ? .notDetermined : .granted),
                        onRequest: {
                            Task {
                                _ = await NotificationManager.requestAuthorization()
                                await refreshNotifPermission()
                            }
                        })
                    PermissionRow(
                        icon: "location.fill", title: "perm_location",
                        status: locationPermissionState,
                        onRequest: { location.request() })
                } header: {
                    Text("perm_section")
                } footer: {
                    Text("perm_help")
                }
                .task { await refreshNotifPermission() }

                // Sprache
                Section("language_section") {
                    Picker("language", selection: $settings.languageCode) {
                        Text("lang_system").tag("system")
                        Text("Deutsch").tag("de")
                        Text("English").tag("en")
                    }
                    .onChange(of: settings.languageCode) { _, _ in showLanguageNote = true }
                    if showLanguageNote {
                        Text("language_restart_note").font(.caption).foregroundStyle(.secondary)
                    }
                }

                // Karte
                Section("display_data_section") {
                    Picker("default_map_mode", selection: $settings.mapStyleRaw) {
                        Text("map_standard").tag("standard")
                        Text("map_hybrid").tag("hybrid")
                        Text("map_satellite").tag("satellite")
                    }
                }

                // Daten
                // Update-Button in eigener Sektion (visuell abgesetzt)
                Section {
                    UpdateCheckButton(isChecking: remoteChecking,
                                      isConfigured: RemoteData.isConfigured) {
                        runManualCheck()
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                } footer: {
                    Text(RemoteData.isConfigured ? "data_section_hint" : "remote_not_configured").font(.caption)
                }

                // Daten-Verwaltung (saubere, abgerundete Sektion)
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label("data_status", systemImage: "clock.arrow.circlepath")
                            Spacer()
                            Text(lastUpdateDate).font(.caption).foregroundStyle(.secondary)
                        }
                        HStack(spacing: 8) {
                            versionChip("data_facilities_short", version: facilitiesVersion)
                            versionChip("data_bonus_short", version: bonusVersion)
                            Spacer()
                        }
                        .padding(.leading, 28)
                    }
                    NavigationLink { SeasonArchiveView() } label: {
                        Label("season_nav_title", systemImage: "archivebox")
                    }
                    NavigationLink { DataExportView() } label: {
                        Label("export_nav_title", systemImage: "square.and.arrow.up")
                    }
                    NavigationLink { DataImportView() } label: {
                        Label("import_nav_title", systemImage: "square.and.arrow.down")
                    }
                    NavigationLink { GeocodeAllView() } label: {
                        Label("geocode_all", systemImage: "mappin.and.ellipse")
                    }
                    Button {
                        showRefreshConfirm = true
                    } label: {
                        Label("refresh_seed", systemImage: "arrow.clockwise")
                    }
                    NavigationLink { ResetDataView() } label: {
                        Label("reset_all_data", systemImage: "trash").foregroundStyle(.red)
                    }
                } header: {
                    Text("data_section")
                }

                // Pro
                if !settings.isPro {
                    Section("pro_section") {
                        Button { paywallFeature = .general; showPaywall = true } label: {
                            HStack {
                                Label("remove_ads", systemImage: "crown.fill")
                                Spacer()
                                Text(store.proPriceText).foregroundStyle(.secondary)
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }
                        }
                        Button("restore_purchases") { Task { await store.restore(settings: settings) } }
                            .font(.footnote)
                    }
                } else {
                    Section { Label("pro_active", systemImage: "checkmark.seal.fill").foregroundStyle(.green) }
                }

                // Wetter
                Section("weather_section") {
                    HStack {
                        Image(systemName: "cloud.sun.fill").foregroundStyle(theme.c1)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("weather_source_title").font(.subheadline.weight(.medium))
                            Text("weather_source_desc").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Link(destination: URL(string: "https://developer.apple.com/weatherkit/")!) {
                        Label("weather_link_apple", systemImage: "apple.logo")
                    }
                    Link(destination: URL(string: "https://developer.apple.com/weatherkit/data-source-attribution/")!) {
                        Label("weather_link_apple_sources", systemImage: "doc.text")
                    }
                    Text("weather_availability_hint")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                // Werbung (nur ohne Pro)
                if !settings.isPro {
                    Section {
                        Button {
                            AdsManager.shared.showPrivacyOptions()
                        } label: {
                            Label("ads_privacy_options", systemImage: "hand.raised.fill")
                        }
                    } header: {
                        Text("ads_section")
                    } footer: {
                        Text("ads_privacy_hint").font(.caption)
                    }
                }

                // Rechtliches
                Section("legal_section") {
                    NavigationLink("privacy_policy") { LegalText(kind: .privacy) }
                    NavigationLink("disclaimer") { LegalText(kind: .disclaimer) }
                    Link(destination: URL(string: "https://www.freizeitticket.at")!) {
                        Label("official_site", systemImage: "safari")
                    }
                }

                Section("feedback_section") {
                    NavigationLink { FeedbackView() } label: {
                        Label("feedback_title", systemImage: "envelope")
                    }
                }

                Section {
                    HStack { Text("app_version"); Spacer(); Text(appVersion).foregroundStyle(.secondary) }
                    Text("independence_notice").font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("nav_more")
            .keyboardDoneButton()
            .sheet(isPresented: $showPaywall) { PaywallView(highlighted: paywallFeature) }
            .confirmationDialog("refresh_seed", isPresented: $showRefreshConfirm, titleVisibility: .visible) {
                Button("refresh_seed_confirm") { SeedData.forceRefresh(modelContext) }
                Button("cancel", role: .cancel) {}
            } message: {
                Text("refresh_seed_confirm_msg")
            }
            .alert("remote_up_to_date", isPresented: $noUpdateFound) {
                Button("ok") {}
            } message: { Text("remote_up_to_date_msg") }
            .alert("update_found_title", isPresented: $showUpdateConfirm) {
                Button("update_download") { applyUpdate() }
                Button("cancel", role: .cancel) {}
            } message: {
                if let peek = pendingPeek { Text(updatePrompt(peek)) }
            }
            .sheet(isPresented: $showReport) {
                if let report = lastReport {
                    UpdateReportView(report: report)
                }
            }
            .task { await store.loadProducts() }
        }
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    // Datenstand-Text (letztes Update)
    private var facilitiesVersion: Int { UserDefaults.standard.integer(forKey: "remoteFacilitiesVersion") }
    private var bonusVersion: Int { UserDefaults.standard.integer(forKey: "remoteBonusVersion") }

    private var lastUpdateDate: String {
        let ts = UserDefaults.standard.double(forKey: "lastDataUpdate")
        guard ts > 0 else { return NSLocalizedString("data_status_never", comment: "") }
        let fmt = DateFormatter()
        fmt.dateStyle = .medium; fmt.timeStyle = .short
        return fmt.string(from: Date(timeIntervalSince1970: ts))
    }

    @ViewBuilder
    private func versionChip(_ labelKey: LocalizedStringKey, version: Int) -> some View {
        HStack(spacing: 4) {
            Text(labelKey).font(.caption2).foregroundStyle(.secondary)
            Text(version > 0 ? "v\(version)" : "–")
                .font(.caption2.weight(.semibold)).foregroundStyle(.primary)
        }
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(theme.c1.opacity(0.1), in: Capsule())
    }

    // Schritt 1: Nur prüfen, ob ein Update verfügbar ist (ohne Änderung).
    private func runManualCheck() {
        remoteChecking = true
        Task {
            let peek = await RemoteData.peekForUpdates()
            await MainActor.run {
                remoteChecking = false
                if peek.hasUpdate {
                    pendingPeek = peek
                    showUpdateConfirm = true
                } else {
                    noUpdateFound = true
                }
            }
        }
    }

    // Schritt 2: Nach Bestätigung anwenden und Diff zeigen.
    private func applyUpdate() {
        remoteChecking = true
        Task {
            let report = await RemoteData.manualRefresh(modelContext)
            await MainActor.run {
                remoteChecking = false
                if let report, report.hasChanges {
                    lastReport = report
                    showReport = true
                } else {
                    noUpdateFound = true
                }
            }
        }
    }

    // Text fürs Bestätigungs-Popup („neue Version gefunden von X")
    private func updatePrompt(_ peek: RemoteData.PeekResult) -> String {
        var lines: [String] = []
        if let f = peek.facilitiesAvailable {
            lines.append(String(format: NSLocalizedString("update_avail_facilities %d %d", comment: ""),
                                peek.facilitiesInstalled, f))
        }
        if let b = peek.bonusAvailable {
            lines.append(String(format: NSLocalizedString("update_avail_bonus %d %d", comment: ""),
                                peek.bonusInstalled, b))
        }
        return lines.joined(separator: "\n")
    }

    private var morningTimeBinding: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(from: DateComponents(hour: settings.morningTipHour, minute: settings.morningTipMinute)) ?? Date()
            },
            set: { newDate in
                let c = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                settings.morningTipHour = c.hour ?? 7
                settings.morningTipMinute = c.minute ?? 30
                if settings.morningTipEnabled {
                    NotificationManager.scheduleMorningTip(hour: settings.morningTipHour, minute: settings.morningTipMinute,
                                                           hasTripToday: false, tripName: nil)
                }
            })
    }

    private var tripTimeBinding: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(from: DateComponents(hour: settings.tripReminderHour, minute: settings.tripReminderMinute)) ?? Date()
            },
            set: { newDate in
                let c = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                settings.tripReminderHour = c.hour ?? 8
                settings.tripReminderMinute = c.minute ?? 0
                // Bestehende Ausflugs-Erinnerungen mit neuer Zeit neu planen
                rescheduleAllTripReminders()
            })
    }

    // Ausflugs-Erinnerung an/aus
    private var tripReminderBinding: Binding<Bool> {
        Binding(
            get: { settings.tripRemindersEnabled },
            set: { newVal in
                if newVal && !settings.isPro {
                    paywallFeature = .notifications; showPaywall = true
                    return
                }
                settings.tripRemindersEnabled = newVal
                Task {
                    if newVal {
                        let granted = await NotificationManager.requestAuthorization()
                        await refreshNotifPermission()
                        if granted { rescheduleAllTripReminders() }
                        else { settings.tripRemindersEnabled = false }
                    } else {
                        NotificationManager.cancelAllTripReminders()
                    }
                }
            })
    }

    // Morgen-Tipp an/aus (kostenlos)
    private var morningTipBinding: Binding<Bool> {
        Binding(
            get: { settings.morningTipEnabled },
            set: { newVal in
                settings.morningTipEnabled = newVal
                Task {
                    if newVal {
                        let granted = await NotificationManager.requestAuthorization()
                        await refreshNotifPermission()
                        if granted {
                            NotificationManager.scheduleMorningTip(hour: settings.morningTipHour, minute: settings.morningTipMinute,
                                                                   hasTripToday: false, tripName: nil)
                        } else { settings.morningTipEnabled = false }
                    } else {
                        NotificationManager.cancelMorningTip()
                    }
                }
            })
    }

    private func rescheduleAllTripReminders() {
        guard settings.tripRemindersEnabled else { return }
        for trip in trips where !trip.isPast {
            NotificationManager.cancelTripReminder(for: trip)
            NotificationManager.scheduleTripReminder(for: trip,
                                                     hour: settings.tripReminderHour,
                                                     minute: settings.tripReminderMinute)
        }
    }

    // Berechtigungsstatus
    private func refreshNotifPermission() async {
        notifPermissionStatus = await NotificationManager.authorizationStatus()
    }

    // Standort-Berechtigung als PermStatus
    private var locationPermissionState: PermStatus {
        switch location.authStatus {
        case .authorizedWhenInUse, .authorizedAlways: return .granted
        case .denied, .restricted: return .denied
        default: return .notDetermined
        }
    }
}

// Berechtigungs-Status
enum PermStatus { case granted, denied, notDetermined }

// Eine Zeile im Berechtigungs-Abschnitt
struct PermissionRow: View {
    @Environment(\.theme) var theme
    let icon: String
    let title: LocalizedStringKey
    let status: PermStatus
    let onRequest: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(statusColor.opacity(0.15)).frame(width: 36, height: 36)
                Image(systemName: icon).font(.subheadline).foregroundStyle(statusColor)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(.medium))
                Text(statusText).font(.caption2).foregroundStyle(statusColor)
            }
            Spacer()
            switch status {
            case .granted:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            case .notDetermined:
                Button(action: onRequest) {
                    Text("perm_request").font(.caption.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(theme.c2.opacity(0.15), in: Capsule())
                }
                .buttonStyle(.plain)
            case .denied:
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Text("perm_settings").font(.caption.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Color.orange.opacity(0.15), in: Capsule())
                        .foregroundStyle(.orange)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 2)
    }

    private var statusColor: Color {
        switch status {
        case .granted: return .green
        case .denied: return .orange
        case .notDetermined: return .secondary
        }
    }
    private var statusText: String {
        switch status {
        case .granted: return NSLocalizedString("perm_granted", comment: "")
        case .denied: return NSLocalizedString("perm_denied", comment: "")
        case .notDetermined: return NSLocalizedString("perm_not_determined", comment: "")
        }
    }
}

struct ThemeSwatch: View {
    let theme: AppTheme
    let selected: Bool
    var locked: Bool = false
    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.hero)
                    .frame(width: 64, height: 64)
                    .shadow(color: theme.c2.opacity(0.4), radius: 6, y: 3)
                    .opacity(locked ? 0.55 : 1)
                Text(theme.emoji).font(.title2).opacity(locked ? 0.5 : 1)
                if selected && !locked {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(.white, lineWidth: 3).frame(width: 64, height: 64)
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.white)
                        .background(Circle().fill(theme.c2)).offset(x: 24, y: -24)
                }
                if locked {
                    Image(systemName: "lock.fill").font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.3), radius: 2)
                }
            }
            Text(theme.name).font(.caption2).foregroundStyle(selected && !locked ? .primary : .secondary)
                .lineLimit(1)
        }
        .frame(width: 80)   // feste Breite -> gleichmäßige Abstände
    }
}

enum LegalKind { case privacy, disclaimer }
struct LegalText: View {
    let kind: LegalKind
    var body: some View {
        ScrollView {
            Text(content)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding()
        }
        .navigationTitle(kind == .privacy ? "privacy_policy" : "disclaimer")
        .navigationBarTitleDisplayMode(.inline)
    }
    private var content: String {
        NSLocalizedString(kind == .privacy ? "privacy_body" : "disclaimer_body", comment: "")
    }
}
