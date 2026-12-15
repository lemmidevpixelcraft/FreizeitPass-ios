//
//  TicketProfilesView.swift
//  FreizeitPass
//
//  Verwaltung mehrerer Freizeitticket-Profile (z.B. Erwachsener, Kind 1, Kind 2)
//  mit je eigenem Preis und eigener Amortisation.
//

import SwiftUI
import SwiftData
import PhotosUI

struct TicketProfilesView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.theme) var theme
    @EnvironmentObject var settings: AppSettings
    @Query(sort: \TicketProfile.sortIndex) private var profiles: [TicketProfile]
    @Query private var visits: [Visit]
    @State private var showingAdd = false
    @State private var editProfile: TicketProfile?
    @State private var showPaywall = false

    private func savedFor(_ profile: TicketProfile) -> Double {
        BonusAmounts.total(visits.filter { SeasonManager.isInCurrentSeason($0.date, settings: settings) }
            .map { $0.saved(for: profile.name) })
    }

    private func addTapped() {
        if !settings.isPro && profiles.count >= Pro.freeProfileLimit {
            showPaywall = true
        } else {
            showingAdd = true
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(String(format: NSLocalizedString("current_ticket_season %@", comment: ""),
                                SeasonManager.label(for: SeasonManager.currentStart(settings: settings))))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section {
                    ForEach(profiles) { p in
                        Button { editProfile = p } label: { ProfileRow(profile: p, saved: savedFor(p)) }
                            .buttonStyle(.plain)
                    }
                    .onDelete(perform: delete)
                } footer: {
                    Text("profiles_footer")
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle("profiles_title")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { addTapped() } label: { Image(systemName: "plus") }
                }
            }
            .overlay {
                if profiles.isEmpty {
                    ContentUnavailableView {
                        Label("profiles_empty_title", systemImage: "person.2.badge.gearshape")
                    } description: {
                        Text("profiles_empty_body")
                    } actions: {
                        Button("profiles_add") { addTapped() }.buttonStyle(.borderedProminent)
                    }
                }
            }
            .sheet(isPresented: $showingAdd) { ProfileEditView() }
            .sheet(item: $editProfile) { ProfileEditView(profile: $0) }
            .sheet(isPresented: $showPaywall) { PaywallView(highlighted: .profiles) }
            .safeAreaInset(edge: .bottom) {
                if !settings.isPro && !profiles.isEmpty {
                    Text("profiles_free_limit").font(.caption2).foregroundStyle(.secondary)
                        .padding(8).frame(maxWidth: .infinity)
                        .background(.ultraThinMaterial)
                }
            }
        }
    }

    private func delete(_ offsets: IndexSet) {
        for i in offsets { context.delete(profiles[i]) }
        try? context.save()
    }
}

struct ProfileRow: View {
    @Environment(\.theme) var theme
    let profile: TicketProfile
    let saved: Double

    private var progress: Double {
        profile.price > 0 ? min(1, saved / profile.price) : 0
    }

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                if let data = profile.photoData, let img = UIImage(data: data) {
                    Image(uiImage: img).resizable().scaledToFill()
                        .frame(width: 44, height: 44).clipShape(Circle())
                } else {
                    Circle().fill(Color(hex: profile.colorHex) ?? theme.c2).frame(width: 44, height: 44)
                    if !profile.symbolName.isEmpty {
                        Image(systemName: profile.symbolName).font(.headline).foregroundStyle(.white)
                    } else {
                        Text(String(profile.name.prefix(1)).uppercased())
                            .font(.headline).foregroundStyle(.white)
                    }
                }
                // kleiner Indikator, wenn Ticket-Fotos hinterlegt sind
                if profile.hasTicketPhotos {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 14)).foregroundStyle(theme.success)
                        .background(Circle().fill(.white).frame(width: 14, height: 14))
                        .offset(x: 16, y: 16)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(profile.name).font(.headline)
                if profile.price > 0 {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.gray.opacity(0.2)).frame(height: 6)
                            Capsule().fill(Color(hex: profile.colorHex) ?? theme.c2)
                                .frame(width: geo.size.width * progress, height: 6)
                        }
                    }.frame(height: 6)
                    Text("\(BonusAmounts.format(saved)) / \(BonusAmounts.format(profile.price)) · \(Int(progress * 100))%")
                        .font(.caption2).foregroundStyle(.secondary)
                } else {
                    Text(BonusAmounts.format(saved)).font(.subheadline.weight(.semibold))
                    Text("profile_no_price").font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
    }
}

struct ProfileEditView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) var theme
    @EnvironmentObject var settings: AppSettings
    @Query private var allProfiles: [TicketProfile]

    private var existing: TicketProfile?
    @State private var name = ""
    @State private var priceText = ""
    @State private var colorHex = "#3B82F6"
    @State private var audience: Audience = .adult
    // Profilbild
    @State private var symbolName = ""
    @State private var photoData: Data?
    @State private var photoItem: PhotosPickerItem?
    // Pro: Ticket-Fotos
    @State private var ticketFront: Data?
    @State private var ticketBack: Data?
    @State private var ticketReceipt: Data?
    @State private var frontItem: PhotosPickerItem?
    @State private var backItem: PhotosPickerItem?
    @State private var receiptItem: PhotosPickerItem?
    @State private var showPaywall = false
    @State private var showSaveError = false

    private var normalizedName: String { VisitSavings.normalizedProfileName(name) }
    private var duplicateName: Bool {
        let key = normalizedName.lowercased()
        return allProfiles.contains { profile in
            profile.persistentModelID != existing?.persistentModelID
                && VisitSavings.normalizedProfileName(profile.name).lowercased() == key
        }
    }
    private var canSave: Bool { !normalizedName.isEmpty && !duplicateName }

    private let palette = ["#3B82F6", "#EF4444", "#10B981", "#F59E0B", "#8B5CF6", "#EC4899", "#14B8A6", "#6366F1"]
    private let symbols = ["", "person.fill", "figure.child", "figure.walk", "figure.roll",
                           "heart.fill", "star.fill", "pawprint.fill", "leaf.fill",
                           "snowflake", "sun.max.fill", "figure.skiing.downhill", "figure.pool.swim"]

    init(profile: TicketProfile? = nil) {
        self.existing = profile
        if let p = profile {
            _name = State(initialValue: p.name)
            _priceText = State(initialValue: p.price == 0 ? "" : String(p.price))
            _colorHex = State(initialValue: p.colorHex)
            _audience = State(initialValue: p.audience)
            _symbolName = State(initialValue: p.symbolName)
            _photoData = State(initialValue: p.photoData)
            _ticketFront = State(initialValue: p.ticketFrontData)
            _ticketBack = State(initialValue: p.ticketBackData)
            _ticketReceipt = State(initialValue: p.ticketReceiptData)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                nameSection
                priceSection
                audienceSection
                imageSection
                if photoData == nil {
                    symbolSection
                    colorSection
                }
                ticketPhotosSection
            }
            .navigationTitle(existing == nil ? "profile_new" : "profile_edit")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showingTariffSheet) {
                TariffProfilePicker { price in
                    priceText = price.rounded() == price ? String(Int(price)) : String(format: "%.2f", price)
                }
            }
            .sheet(isPresented: $showPaywall) { PaywallView(highlighted: .general) }
            .onChange(of: photoItem) { _, item in loadImage(item) { photoData = $0 } }
            .onChange(of: frontItem) { _, item in loadImage(item) { ticketFront = $0 } }
            .onChange(of: backItem) { _, item in loadImage(item) { ticketBack = $0 } }
            .onChange(of: receiptItem) { _, item in loadImage(item) { ticketReceipt = $0 } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("save") { save() }.disabled(!canSave) }
            }
            .alert("profile_save_error_title", isPresented: $showSaveError) {
                Button("done", role: .cancel) {}
            } message: { Text("profile_save_error_message") }
        }
    }

    private var nameSection: some View {
        Section {
            TextField("profile_name_field", text: $name)
                .autocorrectionDisabled(true)
        } header: { Text("profile_name_section") } footer: {
            if duplicateName && !normalizedName.isEmpty {
                Text("profile_name_duplicate").foregroundStyle(.orange)
            }
        }
    }

    private var priceSection: some View {
        Section("profile_price_section") {
            Button { showTariff() } label: {
                HStack {
                    Label("profile_pick_tariff", systemImage: "ticket.fill")
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                }
            }
            HStack {
                Text("profile_price_field"); Spacer()
                TextField("0", text: $priceText).keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing).frame(maxWidth: 100)
            }
        }
    }

    private var audienceSection: some View {
        Section("profile_audience_section") {
            Picker("profile_audience", selection: $audience) {
                ForEach(Audience.allCases, id: \.self) { a in
                    Label(a.labelKey, systemImage: a.symbol).tag(a)
                }
            }
        }
    }

    private var imageSection: some View {
        Section("profile_image_section") {
            HStack {
                Spacer()
                profilePreview
                Spacer()
            }
            PhotosPicker(selection: $photoItem, matching: .images) {
                Label(photoData == nil ? "profile_add_photo" : "profile_change_photo", systemImage: "photo")
            }
            if photoData != nil {
                Button("profile_remove_photo", role: .destructive) { photoData = nil; photoItem = nil }
            }
        }
    }

    private var symbolSection: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(symbols, id: \.self) { sym in
                        symbolSwatch(sym)
                    }
                }.padding(.vertical, 4)
            }
        } header: {
            Text("profile_symbol_section")
        } footer: {
            Text("profile_symbol_hint")
        }
    }

    private func symbolSwatch(_ sym: String) -> some View {
        let isSel = symbolName == sym
        return ZStack {
            Circle().fill(Color(hex: colorHex)?.opacity(0.18) ?? Color.blue.opacity(0.18))
                .frame(width: 40, height: 40)
            if sym.isEmpty {
                Image(systemName: "circle.slash").foregroundStyle(.secondary)
            } else {
                Image(systemName: sym).foregroundStyle(Color(hex: colorHex) ?? .blue)
            }
        }
        .overlay(Circle().strokeBorder(theme.c2, lineWidth: isSel ? 3 : 0))
        .onTapGesture { symbolName = sym }
    }

    private var colorSection: some View {
        Section("profile_color_section") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(palette, id: \.self) { hex in
                        colorSwatch(hex)
                    }
                }.padding(.vertical, 4)
            }
        }
    }

    private func colorSwatch(_ hex: String) -> some View {
        Circle().fill(Color(hex: hex) ?? .blue).frame(width: 36, height: 36)
            .overlay(Circle().strokeBorder(.white, lineWidth: colorHex == hex ? 3 : 0))
            .onTapGesture { colorHex = hex }
    }

    @ViewBuilder
    private var ticketPhotosSection: some View {
        Section {
            if settings.isPro {
                ticketPhotoRow(titleKey: "ticket_photo_front", data: $ticketFront, item: $frontItem)
                ticketPhotoRow(titleKey: "ticket_photo_back", data: $ticketBack, item: $backItem)
                ticketPhotoRow(titleKey: "ticket_photo_receipt", data: $ticketReceipt, item: $receiptItem)
            } else {
                Button { showPaywall = true } label: {
                    HStack {
                        Label("ticket_photo_title", systemImage: "lock.fill")
                        Spacer()
                        ProBadge()
                    }
                }
            }
        } header: {
            Text("ticket_photo_title")
        } footer: {
            Text(settings.isPro ? "ticket_photo_hint" : "ticket_photo_pro_hint")
        }
    }

    // Vorschau des Profilbilds (Foto > Symbol > Initiale auf Farbe)
    private var profilePreview: some View {
        ZStack {
            if let data = photoData, let img = UIImage(data: data) {
                Image(uiImage: img).resizable().scaledToFill()
                    .frame(width: 84, height: 84).clipShape(Circle())
            } else {
                Circle().fill(Color(hex: colorHex) ?? .blue).frame(width: 84, height: 84)
                if !symbolName.isEmpty {
                    Image(systemName: symbolName).font(.system(size: 34)).foregroundStyle(.white)
                } else {
                    Text(String(name.prefix(1)).uppercased())
                        .font(.system(size: 34, weight: .bold)).foregroundStyle(.white)
                }
            }
        }
        .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 2))
        .shadow(color: (Color(hex: colorHex) ?? .blue).opacity(0.4), radius: 8, y: 4)
        .padding(.vertical, 4)
    }

    private func ticketPhotoRow(titleKey: LocalizedStringKey, data: Binding<Data?>, item: Binding<PhotosPickerItem?>) -> some View {
        HStack(spacing: 12) {
            if let d = data.wrappedValue, let img = UIImage(data: d) {
                Image(uiImage: img).resizable().scaledToFill()
                    .frame(width: 54, height: 54).clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                RoundedRectangle(cornerRadius: 8).fill(theme.c1.opacity(0.12))
                    .frame(width: 54, height: 54)
                    .overlay(Image(systemName: "camera").foregroundStyle(.secondary))
            }
            Text(titleKey)
            Spacer()
            if data.wrappedValue != nil {
                Button {
                    data.wrappedValue = nil; item.wrappedValue = nil
                } label: { Image(systemName: "trash").foregroundStyle(.red) }
                .buttonStyle(.plain)
            }
            PhotosPicker(selection: item, matching: .images) {
                Image(systemName: data.wrappedValue == nil ? "plus.circle" : "arrow.triangle.2.circlepath")
            }
        }
    }

    private func loadImage(_ item: PhotosPickerItem?, assign: @escaping (Data?) -> Void) {
        guard let item else { return }
        Task {
            if let data = try? await item.loadTransferable(type: Data.self) {
                assign(downscale(data, maxDimension: 1400))
            }
        }
    }

    private func downscale(_ data: Data, maxDimension: CGFloat) -> Data? {
        guard let img = UIImage(data: data) else { return data }
        let size = img.size
        let scale = min(1, maxDimension / max(size.width, size.height))
        if scale >= 1 { return img.jpegData(compressionQuality: 0.8) ?? data }
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let r = UIGraphicsImageRenderer(size: newSize)
        return r.image { _ in img.draw(in: CGRect(origin: .zero, size: newSize)) }.jpegData(compressionQuality: 0.8)
    }

    @State private var showingTariffSheet = false
    private func showTariff() { showingTariffSheet = true }

    private func save() {
        guard canSave else { return }
        let price = Double(priceText.replacingOccurrences(of: ",", with: ".")) ?? 0
        let newName = normalizedName
        let previousProfile = existing.map { ProfileValues($0) }
        var changedVisits: [(visit: Visit, names: String, savings: String)] = []
        var insertedProfile: TicketProfile?
        do {
            if let p = existing {
                let oldName = VisitSavings.normalizedProfileName(p.name)
                if oldName != newName {
                    let visits = try context.fetch(FetchDescriptor<Visit>())
                    for visit in visits where visit.includesProfile(named: oldName)
                        || visit.profileSavingsMap[oldName] != nil {
                        changedVisits.append((visit, visit.profileNames, visit.profileSavings))
                        let assignment = VisitSavings.renamedProfileAssignment(names: visit.profileList,
                                                                              amounts: visit.profileSavingsMap,
                                                                              from: oldName, to: newName)
                        visit.profileNames = assignment.names.joined(separator: ", ")
                        visit.profileSavings = VisitSavings.encodeAdmissionShares(assignment.amounts)
                    }
                }
                p.name = newName; p.price = price; p.colorHex = colorHex; p.audienceRaw = audience.rawValue
                p.symbolName = symbolName; p.photoData = photoData
                p.ticketFrontData = ticketFront; p.ticketBackData = ticketBack; p.ticketReceiptData = ticketReceipt
            } else {
                let idx = (allProfiles.map { $0.sortIndex }.max() ?? -1) + 1
                let np = TicketProfile(name: newName, price: price, colorHex: colorHex, sortIndex: idx, audience: audience)
                np.symbolName = symbolName; np.photoData = photoData
                np.ticketFrontData = ticketFront; np.ticketBackData = ticketBack; np.ticketReceiptData = ticketReceipt
                context.insert(np)
                insertedProfile = np
            }
            try context.save()
            dismiss()
        } catch {
            for previous in changedVisits {
                previous.visit.profileNames = previous.names
                previous.visit.profileSavings = previous.savings
            }
            if let profile = existing, let previousProfile { previousProfile.restore(profile) }
            if let insertedProfile { context.delete(insertedProfile) }
            showSaveError = true
        }
    }

    private struct ProfileValues {
        let name: String
        let price: Double
        let colorHex: String
        let audienceRaw: String
        let symbolName: String
        let photoData: Data?
        let ticketFrontData: Data?
        let ticketBackData: Data?
        let ticketReceiptData: Data?

        init(_ profile: TicketProfile) {
            name = profile.name; price = profile.price; colorHex = profile.colorHex
            audienceRaw = profile.audienceRaw; symbolName = profile.symbolName
            photoData = profile.photoData; ticketFrontData = profile.ticketFrontData
            ticketBackData = profile.ticketBackData; ticketReceiptData = profile.ticketReceiptData
        }

        func restore(_ profile: TicketProfile) {
            profile.name = name; profile.price = price; profile.colorHex = colorHex
            profile.audienceRaw = audienceRaw; profile.symbolName = symbolName
            profile.photoData = photoData; profile.ticketFrontData = ticketFrontData
            profile.ticketBackData = ticketBackData; profile.ticketReceiptData = ticketReceiptData
        }
    }
}

// Tarif-Picker für Profil-Preis (nutzt die offizielle Freizeitticket-Tarifliste)
struct TariffProfilePicker: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) var theme
    let onPick: (Double) -> Void
    @State private var group = "tariff_individual"
    @State private var phase = "tariff_presale"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("", selection: $group) {
                        ForEach(TariffData.groups, id: \.self) { Text(LocalizedStringKey($0)).tag($0) }
                    }.pickerStyle(.segmented)
                    Picker("", selection: $phase) {
                        ForEach(TariffData.phases, id: \.self) { Text(LocalizedStringKey($0)).tag($0) }
                    }.pickerStyle(.segmented)
                    ForEach(TariffData.filtered(group: group, phase: phase)) { t in
                        Button {
                            onPick(t.price); dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(LocalizedStringKey(t.name)).font(.headline)
                                    Text(t.info).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("€ \(Int(t.price))").font(.title3.bold()).foregroundStyle(theme.c2)
                            }.padding().glassCard(corner: 16)
                        }.buttonStyle(.plain)
                    }
                }.padding()
            }
            .navigationTitle("tariff_picker_title")
            .navigationBarTitleDisplayMode(.inline)
            .background(AppBackground())
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("cancel") { dismiss() } } }
        }
    }
}
