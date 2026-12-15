//
//  VisitEditView.swift
//  FreizeitPass
//
//  Bearbeiten eines bereits erfassten Besuchs: Datum, gesparter Betrag,
//  Begleitung und Foto ändern – oder den Besuch löschen.
//

import SwiftUI
import SwiftData
import PhotosUI

struct VisitEditView: View {
    @Bindable var visit: Visit
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var date = Date()
    @State private var amountText = ""
    @State private var profileAmountTexts: [String: String] = [:]
    @State private var parkingEnabled = false
    @State private var parkingText = ""
    @State private var saveError = false
    @Query private var allVisits: [Visit]
    @State private var companions = ""
    @State private var photoItem: PhotosPickerItem?
    @State private var photoData: Data?
    @State private var showDeleteConfirm = false
    @State private var loaded = false

    private var parkingRule: MountainParkingRule? {
        guard let facility = visit.facility, facility.category == .bergbahn else { return nil }
        return MountainParking.rule(name: facility.name, seedKey: facility.seedKey)
    }
    private var showsParking: Bool { parkingRule != nil || visit.effectiveParkingSavedAmount > 0 }
    private var parkingAmount: Double { parkingEnabled ? (BonusAmounts.parse(parkingText) ?? 0) : 0 }
    private var profileNames: [String] { Array(Set(visit.profileList)).sorted() }
    private var usesProfileAmounts: Bool { !profileNames.isEmpty }
    private var admissionAmount: Double {
        usesProfileAmounts
            ? BonusAmounts.total(profileNames.map { BonusAmounts.parse(profileAmountTexts[$0] ?? "") ?? 0 })
            : (BonusAmounts.parse(amountText) ?? 0)
    }
    private var validAmounts: Bool {
        loaded && (!parkingEnabled || BonusAmounts.parse(parkingText) != nil)
            && (usesProfileAmounts
                ? profileNames.allSatisfy { BonusAmounts.parse(profileAmountTexts[$0] ?? "") != nil }
                : BonusAmounts.parse(amountText) != nil)
    }
    private var parkingAlreadyRecorded: Bool {
        guard let group = parkingRule?.groupID else { return false }
        return allVisits.contains { other in
            guard other.persistentModelID != visit.persistentModelID,
                  other.effectiveParkingSavedAmount > 0, let facility = other.facility else { return false }
            return MountainParking.calendar.isDate(other.date, inSameDayAs: date)
                && MountainParking.rule(name: facility.name, seedKey: facility.seedKey)?.groupID == group
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("date_label", selection: $date, displayedComponents: .date)

                if usesProfileAmounts {
                    Section {
                        ForEach(profileNames, id: \.self) { name in
                            ProfileSavingsRow(name: name, amountText: amountBinding(for: name),
                                              parkingShare: VisitSavings.shares(amount: parkingAmount, names: profileNames)[name] ?? 0)
                        }
                    } header: { Text("visit_profile_amounts") } footer: {
                        Text(LocalizedStringKey(visit.profileSavingsMap.count < profileNames.count
                             ? "visit_profile_legacy_hint" : "visit_profile_amount_hint"))
                    }
                } else {
                    Section("visit_saved_section") {
                        HStack {
                            Text("saved_entry_label"); Spacer()
                            EditableAdmissionAmountField(amountText: $amountText)
                        }
                        Text("visit_admission_price_hint")
                            .font(.caption).foregroundStyle(.secondary)
                        if BonusAmounts.parse(amountText) == nil {
                            Text("bonus_amount_invalid").font(.caption).foregroundStyle(.orange)
                        }
                    }
                }

                if showsParking {
                    ParkingSavingsSection(rule: parkingRule, enabled: $parkingEnabled, amountText: $parkingText,
                                          alreadyRecorded: parkingAlreadyRecorded)
                }
                if showsParking || usesProfileAmounts {
                    Section {
                        HStack {
                            Text("visit_total_saved").font(.headline)
                            Spacer()
                            Text(BonusAmounts.format(BonusAmounts.total([admissionAmount, parkingAmount])))
                                .font(.headline)
                        }
                    }
                }

                Section {
                    TextField("with_whom_optional", text: $companions)
                }

                Section("photo_optional") {
                    if let data = photoData, let img = UIImage(data: data) {
                        Image(uiImage: img).resizable().scaledToFill()
                            .frame(height: 180).frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        Button("remove_photo", role: .destructive) { photoData = nil; photoItem = nil }
                    } else {
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Label("add_photo", systemImage: "photo.badge.plus")
                        }
                    }
                }

                Section {
                    Button(role: .destructive) { showDeleteConfirm = true } label: {
                        Label("visit_delete", systemImage: "trash").frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle("visit_edit_title")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .alert("parking_save_failed_title", isPresented: $saveError) {
                Button("done", role: .cancel) {}
            } message: { Text("parking_save_failed_message") }
            .onAppear(perform: load)
            .onChange(of: photoItem) { _, item in
                Task {
                    if let data = try? await item?.loadTransferable(type: Data.self) {
                        photoData = downscale(data)
                    }
                }
            }
            .confirmationDialog("visit_delete_confirm", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                Button("visit_delete", role: .destructive) {
                    context.delete(visit); try? context.save(); dismiss()
                }
                Button("cancel", role: .cancel) {}
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("save") { save() }.disabled(!validAmounts) }
            }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        date = visit.date
        amountText = String(format: "%.2f", visit.admissionSavedAmount)
        profileAmountTexts = visit.resolvedProfileAdmissionSavings.mapValues { String(format: "%.2f", $0) }
        parkingEnabled = visit.effectiveParkingSavedAmount > 0
        parkingText = parkingEnabled ? String(format: "%.2f", visit.effectiveParkingSavedAmount) : ""
        companions = visit.companions
        photoData = visit.photoData
    }

    private func save() {
        guard validAmounts else { return }
        let admission = admissionAmount
        let parking = showsParking ? parkingAmount : 0
        let previous = (visit.date, visit.savedAmount, visit.parkingSavedAmount, visit.profileSavings, visit.companions, visit.photoData)
        if usesProfileAmounts {
            let shares = Dictionary(uniqueKeysWithValues: profileNames.map {
                ($0, BonusAmounts.parse(profileAmountTexts[$0] ?? "") ?? 0)
            })
            visit.profileSavings = VisitSavings.encodeAdmissionShares(shares)
        }
        visit.date = date
        visit.parkingSavedAmount = parking
        visit.savedAmount = BonusAmounts.total([admission, parking])
        visit.companions = companions
        visit.photoData = photoData
        do {
            try context.save()
            dismiss()
        } catch {
            visit.date = previous.0
            visit.savedAmount = previous.1
            visit.parkingSavedAmount = previous.2
            visit.profileSavings = previous.3
            visit.companions = previous.4
            visit.photoData = previous.5
            saveError = true
        }
    }

    private func amountBinding(for name: String) -> Binding<String> {
        Binding(get: { profileAmountTexts[name] ?? "" }, set: { profileAmountTexts[name] = $0 })
    }

    private func downscale(_ data: Data, maxDimension: CGFloat = 1200) -> Data? {
        guard let img = UIImage(data: data) else { return data }
        let size = img.size
        let scale = min(1, maxDimension / max(size.width, size.height))
        if scale >= 1 { return img.jpegData(compressionQuality: 0.8) ?? data }
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let r = UIGraphicsImageRenderer(size: newSize)
        return r.image { _ in img.draw(in: CGRect(origin: .zero, size: newSize)) }.jpegData(compressionQuality: 0.8)
    }
}
