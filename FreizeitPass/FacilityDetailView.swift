//
//  FacilityDetailView.swift
//  FreizeitPass
//

import SwiftUI
import SwiftData
import MapKit
import PhotosUI

struct FacilityDetailView: View {
    @Bindable var facility: Facility
    @Environment(\.modelContext) private var context
    @State private var showingVisit = false
    @State private var showingEdit = false
    @State private var showingTripPlanner = false
    @State private var showingOccupancy = false
    @State private var showingRouteChooser = false
    @State private var showTariffEdit = false
    @State private var showAllTariffGroups = false
    @Environment(\.locale) private var tariffLocale

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                FacilityHeaderView(facility: facility)
                actionButtons
                FacilityForecastSection(facility: facility)
                occupancySection
                descriptionSection
                infoSection
                tariffsSection
                limitsSection
                linksSection
                notesSection
                visitsSection
            }
            .padding()
        }
        .navigationTitle(facility.name)
        .navigationBarTitleDisplayMode(.inline)
        .background(AppBackground())
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    facility.isFavorite.toggle(); try? context.save()
                } label: {
                    Image(systemName: facility.isFavorite ? "heart.fill" : "heart")
                        .foregroundStyle(.pink)
                }
                .accessibilityLabel(Text(facility.isFavorite ? "favorite_remove" : "favorite_add"))
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showingVisit = true } label: { Label("log_visit", systemImage: "plus") }
                    Button { showingTripPlanner = true } label: { Label("plan_trip", systemImage: "cloud.sun") }
                    Button { showingEdit = true } label: { Label("edit", systemImage: "pencil") }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .sheet(isPresented: $showingVisit) { AddVisitView(facility: facility) }
        .sheet(isPresented: $showingEdit) { EditFacilityView(facility: facility) }
        .sheet(isPresented: $showingTripPlanner) { TripPlannerView(facility: facility) }
        .sheet(isPresented: $showTariffEdit) { TariffEditView(facility: facility) }
        .sheet(isPresented: $showingOccupancy) {
            if let url = URL(string: facility.occupancyURL) {
                OccupancyView(title: facility.name, url: url)
            }
        }
        .sheet(isPresented: $showingRouteChooser) {
            RouteChooserSheet(name: facility.name, lat: facility.latitude, lon: facility.longitude)
        }
    }

    // MARK: - Abschnitte (ausgelagert für schnelleren Compiler)



    private var actionButtons: some View {
        HStack(spacing: 12) {
            Button { showingVisit = true } label: {
                Label("log_visit", systemImage: "plus.circle.fill")
                    .font(.subheadline.bold()).frame(maxWidth: .infinity).padding(.vertical, 10)
                    .foregroundStyle(.white)
                    .background(Gradients.hero, in: RoundedRectangle(cornerRadius: 14))
            }
            Button { showingTripPlanner = true } label: {
                Label("plan_trip", systemImage: "cloud.sun.fill")
                    .font(.subheadline.bold()).frame(maxWidth: .infinity).padding(.vertical, 10)
                    .foregroundStyle(.white)
                    .background(Gradients.sunset, in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }

    @ViewBuilder
    private var occupancySection: some View {
        if !facility.occupancyURL.isEmpty, URL(string: facility.occupancyURL) != nil {
            Button { showingOccupancy = true } label: {
                HStack {
                    Label("occupancy_button", systemImage: "person.3.fill")
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                }
                .padding().glassCard()
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var descriptionSection: some View {
        if !facility.facilityDescription.isEmpty {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "info.circle.fill").foregroundStyle(Palette.blue).font(.title3)
                Text(facility.facilityDescription).font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding().glassCard()
        }
    }

    private var infoSection: some View {
        VStack(spacing: 0) {
            if !facility.address.isEmpty { infoRow("address_label", facility.address); Divider() }
            if !facility.openingHours.isEmpty { infoRow("hours_label", facility.openingHours) }
            if facility.remainingFreeEntries != nil, (!facility.address.isEmpty || !facility.openingHours.isEmpty) { Divider() }
            if let r = facility.remainingFreeEntries { infoRow("free_left_label", "\(r)") }
        }
        .padding().glassCard()
    }

    private struct TariffGroup: Identifiable {
        let name: String
        let tariffs: [FacilityTariff]
        var id: String { name }
    }

    private var tariffGroups: [TariffGroup] {
        let grouped = Dictionary(grouping: facility.tariffsArray) { tariff in
            TariffPresentation.groupName(tariff.name, audience: tariff.audience.rawValue)
        }
        return grouped.map { name, tariffs in
            TariffGroup(name: name, tariffs: tariffs.sorted { lhs, rhs in
                let l = TariffPresentation.audienceRank(lhs.audience.rawValue)
                let r = TariffPresentation.audienceRank(rhs.audience.rawValue)
                if l != r { return l < r }
                return lhs.price > rhs.price
            })
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func tariffGroupCard(_ group: TariffGroup) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "ticket.fill")
                    .font(.subheadline).foregroundStyle(Palette.green)
                    .accessibilityHidden(true)
                Text(group.name).font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            ForEach(group.tariffs) { tariff in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(tariff.audience.labelKey)
                        .font(.subheadline).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Text(TariffPresentation.priceText(tariff.price, locale: tariffLocale))
                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                        .fixedSize(horizontal: true, vertical: false)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.green.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.green.opacity(0.14)))
    }

    @ViewBuilder
    private var tariffsSection: some View {
        let groups = tariffGroups
        if !groups.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    SectionTitle(text: "tariffs_section", color: Palette.green)
                    Spacer(minLength: 8)
                    Button { showTariffEdit = true } label: {
                        Label("edit", systemImage: "pencil").font(.caption.weight(.semibold))
                    }
                }
                ForEach(showAllTariffGroups ? groups : Array(groups.prefix(4))) { group in
                    tariffGroupCard(group)
                }
                if groups.count > 4 {
                    Button {
                        showAllTariffGroups.toggle()
                    } label: {
                        HStack {
                            Text(LocalizedStringKey(showAllTariffGroups ? "tariffs_show_less" : "tariffs_show_all"))
                            Spacer()
                            if !showAllTariffGroups {
                                Text("\(groups.count)").monospacedDigit()
                            }
                            Image(systemName: showAllTariffGroups ? "chevron.up" : "chevron.down")
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).foregroundStyle(Color.accentColor)
                }
                Text("tariffs_hint").font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding().glassCard()
        } else {
            Button { showTariffEdit = true } label: {
                Label("tariffs_add", systemImage: "plus.circle")
                    .frame(maxWidth: .infinity, alignment: .leading).padding().glassCard()
            }.buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var limitsSection: some View {
        if !facility.limitSummary.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "limit_section", color: facility.hasReachedLimit ? Palette.orange : Palette.blue)
                ForEach(facility.limitSummary, id: \.self) { s in
                    Label(s, systemImage: facility.hasReachedLimit ? "exclamationmark.triangle.fill" : "ticket.fill")
                        .font(.subheadline)
                        .foregroundStyle(facility.hasReachedLimit ? Palette.orange : .primary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding().glassCard()
        }
    }

    private var linksSection: some View {
        VStack(spacing: 12) {
            if !facility.websiteURL.isEmpty, let url = URL(string: facility.websiteURL) {
                Link(destination: url) {
                    Label("open_website", systemImage: "safari").frame(maxWidth: .infinity, alignment: .leading)
                }
                Divider()
            }
            Button {
                showingRouteChooser = true
            } label: {
                Label("route_there", systemImage: "car.fill").frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding().glassCard()
    }

    @ViewBuilder
    private var notesSection: some View {
        if !facility.notes.isEmpty {
            Text(facility.notes).font(.callout).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding().glassCard()
        }
    }

    private var visitsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "my_visits_short", color: Palette.green)
            Text(String(format: NSLocalizedString("saved_here %@", comment: ""),
                        CurrencyFmt.string(facility.totalSaved, fractionDigits: 0)))
                .font(.caption).foregroundStyle(.secondary)
            Text(String(format: NSLocalizedString("current_ticket_season %@", comment: ""),
                        SeasonManager.label(for: SeasonManager.currentStartStored)))
                .font(.caption).foregroundStyle(.secondary)
            if facility.currentSeasonVisits.isEmpty {
                Text("no_visits_current_season").foregroundStyle(.secondary).padding(.vertical, 8)
            } else {
                ForEach(facility.currentSeasonVisits.sorted { $0.date > $1.date }) { v in
                    VisitDetailRow(visit: v)
                    Divider()
                }
            }
            let previous = facility.visitsArray.filter { $0.date < SeasonManager.currentStartStored }
            if !previous.isEmpty {
                DisclosureGroup("previous_ticket_visits") {
                    ForEach(previous.sorted { $0.date > $1.date }) { v in
                        Text(SeasonManager.label(for: SeasonManager.seasonStart(containing: v.date)))
                            .font(.caption2).foregroundStyle(.secondary)
                        VisitDetailRow(visit: v)
                        Divider()
                    }
                }
            }
        }
        .padding().glassCard()
    }

    private func openAppleMaps() {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: facility.coordinate))
        item.name = facility.name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
    }

    private func openGoogleMaps() {
        let lat = facility.latitude, lon = facility.longitude
        // App-Schema bevorzugen, sonst Web-Fallback
        if let appURL = URL(string: "comgooglemaps://?daddr=\(lat),\(lon)&directionsmode=driving"),
           UIApplication.shared.canOpenURL(appURL) {
            UIApplication.shared.open(appURL)
        } else if let webURL = URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(lat),\(lon)") {
            UIApplication.shared.open(webURL)
        }
    }

    private func infoRow(_ k: LocalizedStringKey, _ v: String) -> some View {
        HStack { Text(k).foregroundStyle(.secondary); Spacer(); Text(v).multilineTextAlignment(.trailing) }
            .padding(.vertical, 2)
    }
}

extension Facility {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}

// Besuchszeile in der Einrichtungs-Detailansicht (mit Wetter + Foto)
struct VisitDetailRow: View {
    @Bindable var visit: Visit
    @Environment(\.modelContext) private var context
    @State private var showEdit = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(visit.date, style: .date).font(.subheadline.weight(.medium))
                Spacer()
                Text(CurrencyFmt.string(visit.savedAmount, fractionDigits: 2)).foregroundStyle(Palette.green).bold()
                Menu {
                    Button { showEdit = true } label: { Label("edit", systemImage: "pencil") }
                    Button(role: .destructive) {
                        context.delete(visit); try? context.save()
                    } label: { Label("delete", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if visit.effectiveParkingSavedAmount > 0 {
                Text(String(format: NSLocalizedString("parking_visit_breakdown %@ %@", comment: ""),
                            BonusAmounts.format(visit.admissionSavedAmount), BonusAmounts.format(visit.effectiveParkingSavedAmount)))
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                if visit.hasWeather, let code = visit.weatherCode {
                    WeatherDetailView(code: code,
                                      tempMax: visit.weatherTempMax,
                                      tempMin: visit.weatherTempMin,
                                      precipitation: visit.weatherPrecip,
                                      compact: true)
                        .foregroundStyle(.secondary)
                }
                if !visit.companions.isEmpty {
                    Label(visit.companions, systemImage: "person.2.fill")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if let data = visit.photoData, let img = UIImage(data: data) {
                Image(uiImage: img).resizable().scaledToFill()
                    .frame(height: 150).frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture { showEdit = true }
        .contextMenu {
            Button { showEdit = true } label: { Label("edit", systemImage: "pencil") }
            Button(role: .destructive) {
                context.delete(visit); try? context.save()
            } label: { Label("delete", systemImage: "trash") }
        }
        .sheet(isPresented: $showEdit) { VisitEditView(visit: visit) }
        .loadsWeather(for: visit)
    }
}

// MARK: - Besuch eintragen

struct AddVisitView: View {
    @Bindable var facility: Facility
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) var theme
    @Query(sort: \TicketProfile.sortIndex) private var profiles: [TicketProfile]
    @State private var date = Date()
    @State private var companions = ""
    @State private var parkingEnabled = false
    @State private var parkingText = ""
    @State private var saveError = false
    @Query private var allVisits: [Visit]
    @State private var savedText: String
    @State private var pickerItem: PhotosPickerItem?
    @State private var photoData: Data?
    @State private var selectedProfiles: Set<String> = []
    // Transient SwiftData identity, never the (potentially duplicated) tariff name.
    @State private var profileTariff: [String: PersistentIdentifier] = [:]
    @Environment(\.locale) private var tariffLocale
    @State private var profileAmountTexts: [String: String] = [:]
    @State private var defaultsLoaded = false

    init(facility: Facility) {
        self.facility = facility
        let topTariff = (facility.tariffs ?? []).map { $0.price }.max() ?? 0
        let p = topTariff > 0 ? topTariff : facility.price(for: Season.current)
        _savedText = State(initialValue: p.rounded() == p ? String(Int(p)) : String(format: "%.2f", p))
    }

    private var limitReachedForDate: Bool {
        let start = SeasonManager.seasonStart(containing: date)
        return facility.hasReachedLimit(seasonStart: start, seasonEnd: SeasonManager.seasonEnd(for: start))
    }

    private var hasProfiles: Bool { !profiles.isEmpty }
    private var hasSelectedProfiles: Bool { !selectedProfiles.isEmpty }
    private var hasTariffs: Bool { !facility.tariffsArray.isEmpty }

    // Prefer the profile's audience, then an explicitly general tariff.
    // Never silently suggest a different age group's price.
    private func defaultTariff(for audience: Audience) -> FacilityTariff? {
        TariffPresentation.preferredTariff(in: facility.tariffsArray, for: audience.rawValue) {
            $0.audience.rawValue
        }
    }

    private func orderedTariffs(for audience: Audience) -> [FacilityTariff] {
        facility.tariffsArray.sorted { lhs, rhs in
            let l = TariffPresentation.preferenceRank(lhs.audience.rawValue, for: audience.rawValue)
            let r = TariffPresentation.preferenceRank(rhs.audience.rawValue, for: audience.rawValue)
            if l != r { return l < r }
            let left = TariffPresentation.groupName(lhs.name, audience: lhs.audience.rawValue)
            let right = TariffPresentation.groupName(rhs.name, audience: rhs.audience.rawValue)
            if left != right { return left.localizedStandardCompare(right) == .orderedAscending }
            let la = TariffPresentation.audienceRank(lhs.audience.rawValue)
            let ra = TariffPresentation.audienceRank(rhs.audience.rawValue)
            if la != ra { return la < ra }
            return lhs.price > rhs.price
        }
    }

    private func tariff(for id: PersistentIdentifier) -> FacilityTariff? {
        TariffPresentation.tariff(with: id, in: facility.tariffsArray) { $0.persistentModelID }
    }

    private func tariffLabel(_ tariff: FacilityTariff) -> Text {
        let name = TariffPresentation.groupName(tariff.name, audience: tariff.audience.rawValue)
        let price = TariffPresentation.priceText(tariff.price, locale: tariffLocale)
        return Text("\(Text(name)) · \(Text(tariff.audience.labelKey)) · \(price)")
    }

    // Gesamtsumme aus den pro Profil gewählten Tarifen
    private var totalFromProfiles: Double {
        BonusAmounts.total(selectedProfiles.map { BonusAmounts.parse(profileAmountTexts[$0] ?? "") ?? 0 })
    }
    private var admissionShares: [String: Double] {
        Dictionary(uniqueKeysWithValues: selectedProfiles.map {
            ($0, limitReachedForDate ? 0 : (BonusAmounts.parse(profileAmountTexts[$0] ?? "") ?? 0))
        })
    }

    private var parkingRule: MountainParkingRule? {
        guard facility.category == .bergbahn else { return nil }
        return MountainParking.rule(name: facility.name, seedKey: facility.seedKey)
    }
    private var parkingAmount: Double { parkingEnabled ? (BonusAmounts.parse(parkingText) ?? 0) : 0 }
    private var admissionAmount: Double {
        limitReachedForDate ? 0 : (hasSelectedProfiles ? totalFromProfiles : (BonusAmounts.parse(savedText) ?? 0))
    }
    private var combinedAmount: Double { BonusAmounts.total([admissionAmount, parkingAmount]) }
    private var validAmounts: Bool {
        (!parkingEnabled || BonusAmounts.parse(parkingText) != nil)
            && (limitReachedForDate || (hasSelectedProfiles
                ? selectedProfiles.allSatisfy {
                    TariffPresentation.validProfileAmount(profileAmountTexts[$0] ?? "")
                }
                : BonusAmounts.parse(savedText) != nil))
    }
    private var parkingAlreadyRecorded: Bool {
        guard let group = parkingRule?.groupID else { return false }
        return allVisits.contains { visit in
            guard visit.effectiveParkingSavedAmount > 0, let other = visit.facility else { return false }
            return MountainParking.calendar.isDate(visit.date, inSameDayAs: date)
                && MountainParking.rule(name: other.name, seedKey: other.seedKey)?.groupID == group
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                if limitReachedForDate {
                    Section {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            Text("limit_reached_hint").font(.caption)
                        }
                    }
                    .listRowBackground(Color.orange.opacity(0.12))
                }
                DatePicker("date_label", selection: $date, displayedComponents: .date)
                TextField("with_whom_optional", text: $companions)

                // Wer war dabei + welches Ticket je Person
                if hasProfiles {
                    Section {
                        ForEach(profiles) { profile in
                            profileSelectionRow(profile)
                        }
                    } header: { Text("visit_who") } footer: {
                        Text(LocalizedStringKey(hasTariffs ? "visit_profile_tariff_hint" : "visit_profile_amount_hint"))
                    }

                    // Every selected profile contributes its own admission amount.
                    if hasSelectedProfiles {
                        Section {
                            HStack {
                                Text("saved_entry_label").font(.headline)
                                Spacer()
                                Text(BonusAmounts.format(admissionAmount)).font(.title3.bold()).foregroundStyle(theme.success)
                            }
                        }
                    }
                }

                // A visit without selected profiles can still use a manual total.
                if !hasSelectedProfiles {
                    Section("visit_saved_section") {
                        HStack {
                            Text("saved_entry_label"); Spacer()
                            EditableAdmissionAmountField(amountText: $savedText)
                        }
                        Text("visit_admission_price_hint")
                            .font(.caption).foregroundStyle(.secondary)
                        if BonusAmounts.parse(savedText) == nil {
                            Text("bonus_amount_invalid").font(.caption).foregroundStyle(.orange)
                        }
                        if hasTariffs {
                            Text("visit_pick_tariff").font(.caption).foregroundStyle(.secondary)
                            ForEach(facility.tariffsArray) { t in
                                Button {
                                    savedText = intOrDec(t.price)
                                } label: {
                                    HStack {
                                        Image(systemName: t.audience.symbol)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(TariffPresentation.groupName(t.name, audience: t.audience.rawValue))
                                            Text(t.audience.labelKey).font(.caption).foregroundStyle(.secondary)
                                        }
                                        Spacer(minLength: 8)
                                        Text(TariffPresentation.priceText(t.price, locale: tariffLocale))
                                            .foregroundStyle(.secondary).fixedSize(horizontal: true, vertical: false)
                                    }.font(.subheadline)
                                }.buttonStyle(.plain)
                            }
                        } else if facility.hasSeasonalPrices {
                            HStack(spacing: 8) {
                                Button { savedText = priceString(.summer) } label: {
                                    Label("season_summer", systemImage: "sun.max.fill")
                                }.buttonStyle(.bordered).tint(.orange)
                                Button { savedText = priceString(.winter) } label: {
                                    Label("season_winter", systemImage: "snowflake")
                                }.buttonStyle(.bordered).tint(.blue)
                            }.font(.caption)
                        }
                    }
                }

                if let rule = parkingRule {
                    ParkingSavingsSection(rule: rule, enabled: $parkingEnabled, amountText: $parkingText,
                                          alreadyRecorded: parkingAlreadyRecorded)
                    Section {
                        HStack {
                            Text("visit_total_saved").font(.headline)
                            Spacer()
                            Text(BonusAmounts.format(combinedAmount)).font(.headline).foregroundStyle(theme.success)
                        }
                    }
                }

                Section("photo_optional") {
                    if let data = photoData, let img = UIImage(data: data) {
                        Image(uiImage: img).resizable().scaledToFill()
                            .frame(height: 180).frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        Button("remove_photo", role: .destructive) { photoData = nil; pickerItem = nil }
                    } else {
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            Label("add_photo", systemImage: "photo.badge.plus")
                        }
                    }
                }
            }
            .navigationTitle("log_visit").navigationBarTitleDisplayMode(.inline)
            .alert("parking_save_failed_title", isPresented: $saveError) {
                Button("done", role: .cancel) {}
            } message: { Text("parking_save_failed_message") }
            .onAppear { setupDefaults() }
            .onChange(of: pickerItem) { _, newItem in
                Task {
                    if let data = try? await newItem?.loadTransferable(type: Data.self) {
                        photoData = downscale(data, maxDimension: 1200)
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("save") { save() }.disabled(!validAmounts) }
            }
            .keyboardDoneButton()
        }
    }

    private func bindingForProfile(_ p: TicketProfile) -> Binding<PersistentIdentifier?> {
        Binding(
            get: {
                guard let id = profileTariff[p.name], tariff(for: id) != nil else { return nil }
                return id
            },
            set: { id in
                if let id, let selected = tariff(for: id) {
                    profileTariff[p.name] = id
                    profileAmountTexts[p.name] = intOrDec(selected.price)
                } else {
                    // Manual mode keeps the current amount editable.
                    profileTariff.removeValue(forKey: p.name)
                }
            })
    }

    private func toggleProfile(_ p: TicketProfile) {
        if selectedProfiles.contains(p.name) {
            selectedProfiles.remove(p.name)
        } else {
            selectedProfiles.insert(p.name)
            initializeProfile(p)
        }
    }

    private func amountBinding(for name: String) -> Binding<String> {
        Binding(get: { profileAmountTexts[name] ?? "" }, set: { profileAmountTexts[name] = $0 })
    }

    private func profileSelectionRow(_ profile: TicketProfile) -> some View {
        let isOn = selectedProfiles.contains(profile.name)
        let parkingShare = VisitSavings.shares(amount: parkingAmount, names: Array(selectedProfiles))[VisitSavings.normalizedProfileName(profile.name)] ?? 0
        return VStack(spacing: 8) {
            Button { toggleProfile(profile) } label: {
                HStack(spacing: 12) {
                    Circle().fill(Color(hex: profile.colorHex) ?? .blue).frame(width: 26, height: 26)
                        .overlay(Image(systemName: profile.audience.symbol).font(.caption2).foregroundStyle(.white))
                    Text(profile.name)
                    Spacer()
                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isOn ? Color(hex: profile.colorHex) ?? .blue : .secondary)
                }
            }
            .buttonStyle(.plain)
            if isOn {
                if hasTariffs {
                    Picker("visit_ticket_for", selection: bindingForProfile(profile)) {
                        Text("tariffs_manual_amount").tag(nil as PersistentIdentifier?)
                        ForEach(orderedTariffs(for: profile.audience)) { tariff in
                            tariffLabel(tariff).tag(Optional(tariff.persistentModelID))
                        }
                    }
                    .pickerStyle(.menu).font(.caption)
                }
                if limitReachedForDate {
                    Text(BonusAmounts.format(0)).font(.caption).foregroundStyle(.secondary)
                } else {
                    ProfileSavingsRow(name: profile.name, amountText: amountBinding(for: profile.name),
                                      parkingShare: parkingShare, showsName: false)
                    if (profileAmountTexts[profile.name] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("tariffs_enter_amount").font(.caption).foregroundStyle(.orange)
                    }
                }
            }
        }
    }

    private func initializeProfile(_ profile: TicketProfile) {
        // Returning to a previously selected profile must preserve manual edits.
        guard profileAmountTexts[profile.name] == nil else { return }
        if let suggested = defaultTariff(for: profile.audience) {
            profileTariff[profile.name] = suggested.persistentModelID
            profileAmountTexts[profile.name] = intOrDec(suggested.price)
        } else if hasTariffs {
            profileAmountTexts[profile.name] = ""
        } else {
            profileAmountTexts[profile.name] = intOrDec(BonusAmounts.parse(savedText) ?? 0)
        }
    }

    private func setupDefaults() {
        guard !defaultsLoaded else { return }
        defaultsLoaded = true
        selectedProfiles = Set(profiles.map { $0.name })
        for profile in profiles { initializeProfile(profile) }
    }

    private func save() {
        guard validAmounts else { return }
        let admission = admissionAmount
        let parking = parkingRule != nil ? parkingAmount : 0
        let shares = admissionShares
        let visit = Visit(date: date, companions: companions,
                          savedAmount: BonusAmounts.total([admission, parking]),
                          photoData: photoData, facility: facility, parkingSavedAmount: parking)
        visit.profileSavings = VisitSavings.encodeAdmissionShares(shares)
        visit.profileNames = VisitSavings.normalizedProfileNames(Array(selectedProfiles)).joined(separator: ", ")
        context.insert(visit)
        do {
            try context.save()
            dismiss()
        } catch {
            context.delete(visit)
            saveError = true
        }
    }

    private func intOrDec(_ p: Double) -> String {
        p.rounded() == p ? String(Int(p)) : String(format: "%.2f", p)
    }
    private func priceString(_ season: Season) -> String {
        let p = facility.price(for: season)
        return intOrDec(p)
    }
    private func downscale(_ data: Data, maxDimension: CGFloat) -> Data? {
        guard let img = UIImage(data: data) else { return nil }
        let size = img.size
        let scale = min(1, maxDimension / max(size.width, size.height))
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let r = UIGraphicsImageRenderer(size: newSize)
        return r.image { _ in img.draw(in: CGRect(origin: .zero, size: newSize)) }.jpegData(compressionQuality: 0.8)
    }
}

// MARK: - Ausflug planen (Wettervorhersage)

struct TripPlannerView: View {
    let facility: Facility
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @EnvironmentObject var settings: AppSettings
    @State private var date = Date()
    @State private var note = ""
    @State private var saved = false
    @State private var saveError = false
    @State private var snapshotWeather: DayWeather?
    @State private var showPaywall = false

    private var maxDate: Date { Calendar.current.date(byAdding: .day, value: 16, to: Date()) ?? Date() }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    DatePicker("trip_date", selection: $date, in: Date()...maxDate, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .padding().glassCard()

                    TripWeatherCard(facility: facility, date: date)

                    TextField("trip_note_field", text: $note, axis: .vertical)
                        .padding().glassCard()

                    // Ausflug speichern – je nach Pro-Status
                    if settings.isPro {
                        saveTripButton
                        Text("trip_save_hint").font(.caption).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
                    } else {
                        lockedSaveSection
                    }

                    if saveError {
                        Label("trip_save_error", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption).foregroundStyle(.orange)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
                    }
                }
                .padding()
            }
            .navigationTitle("plan_trip").navigationBarTitleDisplayMode(.inline)
            .background(AppBackground())
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("done") { dismiss() } } }
            .sheet(isPresented: $showPaywall) { PaywallView(highlighted: .calendar) }
        }
    }

    // Normaler Speichern-Button (Pro)
    @ViewBuilder
    private var saveTripButton: some View {
        Button {
            Task { await saveTrip() }
        } label: {
            Label(saved ? "trip_saved" : "trip_save",
                  systemImage: saved ? "checkmark.circle.fill" : "calendar.badge.plus")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .foregroundStyle(.white)
                .background(saved ? AnyShapeStyle(Gradients.success) : AnyShapeStyle(Gradients.hero),
                            in: RoundedRectangle(cornerRadius: 16))
        }
        .disabled(saved)
    }

    // Gesperrter Zustand: kompakte, zentrierte Karte statt breitem grauen Balken
    @ViewBuilder
    private var lockedSaveSection: some View {
        VStack(spacing: 12) {
            // Dezente Zeile: Funktion sichtbar, aber klar gesperrt
            HStack(spacing: 10) {
                Image(systemName: "calendar.badge.plus")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("trip_save")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Image(systemName: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(Color.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(Color.secondary.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            )

            // Hinweistext
            Text("trip_save_pro_hint")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)

            // Kompakter, zentrierter Call-to-Action (nicht über volle Breite)
            Button {
                showPaywall = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "crown.fill").font(.footnote)
                    Text("trip_unlock_pro").font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 22)
                .padding(.vertical, 11)
                .background(Gradients.hero, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
    }

    private func saveTrip() async {
        // Wetter-Snapshot holen (falls Koordinaten vorhanden)
        if facility.hasCoordinates {
            snapshotWeather = await WeatherService.fetch(lat: facility.latitude, lon: facility.longitude, date: date)
        }
        let trip = Trip(date: date, facilityName: facility.name,
                        facilityLat: facility.latitude, facilityLon: facility.longitude,
                        categoryRaw: facility.categoryRaw, note: note)
        if let w = snapshotWeather {
            trip.weatherCode = w.weatherCode
            trip.weatherTempMax = w.tempMax
            trip.weatherTempMin = w.tempMin
            trip.weatherPrecip = w.precipitationMm
        }
        context.insert(trip)
        do {
            try context.save()
        } catch {
            // Speichern fehlgeschlagen -> nicht als Erfolg markieren
            saveError = true
            return
        }

        // Erinnerung einplanen (falls Ausflugs-Erinnerungen an)
        if settings.tripRemindersEnabled {
            NotificationManager.scheduleTripReminder(for: trip,
                hour: settings.tripReminderHour, minute: settings.tripReminderMinute)
            trip.reminderScheduled = true
            try? context.save()
        }
        withAnimation { saved = true }
    }
}
