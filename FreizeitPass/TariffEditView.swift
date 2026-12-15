//
//  TariffEditView.swift
//  FreizeitPass
//
//  Bearbeiten der Eintritts-Tarife („Eintrittspreise ohne Freizeitticket")
//  einer Einrichtung: umbenennen, Preis ändern, hinzufügen, löschen.
//

import SwiftUI
import SwiftData

struct TariffEditView: View {
    @Bindable var facility: Facility
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    // Arbeitskopie als einfache Struktur, damit Abbrechen möglich ist
    @State private var rows: [Row] = []

    struct Row: Identifiable {
        let id = UUID()
        var name: String
        var priceText: String
        var audience: Audience
        var existing: FacilityTariff?   // vorhandenes Objekt (zum Aktualisieren)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("tariffs_edit_intro")
                        .font(.callout).foregroundStyle(.secondary)
                }

                Section {
                    ForEach($rows) { $row in
                        VStack(spacing: 8) {
                            TextField("tariffs_name_ph", text: $row.name)
                                .font(.subheadline.weight(.medium))
                            HStack {
                                Picker("", selection: $row.audience) {
                                    ForEach(Audience.allCases, id: \.self) { a in
                                        Label(a.labelKey, systemImage: a.symbol).tag(a)
                                    }
                                }
                                .labelsHidden()
                                Spacer()
                                Text("€")
                                TextField("0", text: $row.priceText)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.trailing)
                                    .frame(maxWidth: 80)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .onDelete { idx in rows.remove(atOffsets: idx) }

                    Button {
                        rows.append(Row(name: "", priceText: "", audience: .adult, existing: nil))
                    } label: {
                        Label("tariffs_add_row", systemImage: "plus.circle.fill")
                    }
                } header: {
                    Text("tariffs_section")
                } footer: {
                    Text("tariffs_edit_hint")
                }
            }
            .navigationTitle("tariffs_edit_title")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .onAppear(perform: load)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("save") { save() } }
            }
        }
    }

    private func load() {
        guard rows.isEmpty else { return }
        rows = facility.tariffsArray.map {
            Row(name: $0.name,
                priceText: $0.price.rounded() == $0.price ? String(Int($0.price)) : String(format: "%.2f", $0.price),
                audience: $0.audience,
                existing: $0)
        }
        if rows.isEmpty {
            rows = [Row(name: "", priceText: "", audience: .adult, existing: nil)]
        }
    }

    private func save() {
        // gültige Zeilen (Name nicht leer)
        let valid = rows.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }

        // vorhandene Objekte, die nicht mehr in den Zeilen sind -> löschen
        let keptIDs = Set(valid.compactMap { $0.existing?.persistentModelID })
        for t in facility.tariffsArray where !keptIDs.contains(t.persistentModelID) {
            context.delete(t)
        }

        // aktualisieren / neu anlegen
        var newList: [FacilityTariff] = []
        for row in valid {
            let price = Double(row.priceText.replacingOccurrences(of: ",", with: ".")) ?? 0
            if let ex = row.existing {
                ex.name = row.name.trimmingCharacters(in: .whitespaces)
                ex.price = price
                ex.audienceRaw = row.audience.rawValue
                newList.append(ex)
            } else {
                newList.append(FacilityTariff(name: row.name.trimmingCharacters(in: .whitespaces),
                                              price: price, audience: row.audience, facility: facility))
            }
        }
        facility.tariffs = newList

        // Einrichtung als vom Nutzer geändert markieren, damit ein Seed-Update
        // diese Preise nicht überschreibt
        if !facility.isUserAdded { facility.isUserEdited = true }

        try? context.save()
        dismiss()
    }
}
