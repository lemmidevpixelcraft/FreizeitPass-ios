//
//  TariffPickerView.swift
//  FreizeitPass
//
//  Created by Simon Außerlechner on 20.06.26.
//


//
//  TariffPickerView.swift
//  FreizeitPass
//
//  Anklickbarer Ticketpreis-Picker – komplett ohne Tastatur.
//  Gruppe (Einzel/Familie) + Phase (Vorverkauf/Normal) wählen, dann Tarif tippen.
//

import SwiftUI

struct TariffPickerView: View {
    @EnvironmentObject var settings: AppSettings
    @Environment(\.theme) var theme
    @Environment(\.dismiss) private var dismiss

    @State private var group = "tariff_individual"
    @State private var phase = "tariff_presale"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Gruppe
                    Picker("", selection: $group) {
                        ForEach(TariffData.groups, id: \.self) { Text(LocalizedStringKey($0)).tag($0) }
                    }.pickerStyle(.segmented)

                    // Phase
                    Picker("", selection: $phase) {
                        ForEach(TariffData.phases, id: \.self) { Text(LocalizedStringKey($0)).tag($0) }
                    }.pickerStyle(.segmented)

                    // Tarife
                    VStack(spacing: 10) {
                        ForEach(TariffData.filtered(group: group, phase: phase)) { tariff in
                            Button {
                                settings.ticketPrice = tariff.price
                                dismiss()
                            } label: {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(LocalizedStringKey(tariff.name)).font(.headline)
                                        Text(tariff.info).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text("€ \(Int(tariff.price))").font(.title3.weight(.bold))
                                        .foregroundStyle(isSelected(tariff) ? .white : theme.c2)
                                        .padding(.horizontal, 12).padding(.vertical, 6)
                                        .background(isSelected(tariff) ? AnyShapeStyle(theme.hero) : AnyShapeStyle(theme.c2.opacity(0.12)),
                                                    in: Capsule())
                                    if isSelected(tariff) {
                                        Image(systemName: "checkmark.circle.fill").foregroundStyle(theme.success)
                                    }
                                }
                                .padding().glassCard(corner: 16)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text("tariff_note").font(.caption2).foregroundStyle(.secondary)
                }
                .padding()
            }
            .navigationTitle("tariff_picker_title")
            .navigationBarTitleDisplayMode(.inline)
            .background(AppBackground())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("cancel") { dismiss() } }
            }
        }
    }

    private func isSelected(_ t: Tariff) -> Bool {
        abs(settings.ticketPrice - t.price) < 0.01
    }
}