//
//  SeasonArchiveView.swift
//  FreizeitPass
//
//  Alte Saison abschließen und archivierte Saisonen ansehen.
//

import SwiftUI
import SwiftData

struct SeasonArchiveView: View {
    @EnvironmentObject var settings: AppSettings
    @Environment(\.theme) var theme
    @Query private var visits: [Visit]

    @State private var archived: [ArchivedSeason] = []
    @State private var showConfirm = false
    @State private var showTariffPicker = false
    @State private var justArchived: ArchivedSeason?
    @State private var shareData: SeasonShareData?

    private var seasonStart: Date { SeasonManager.currentStart(settings: settings) }
    private var seasonEnd: Date { SeasonManager.seasonEnd(for: seasonStart) }
    private var currentLabel: String { SeasonManager.label(for: seasonStart) }
    private var currentVisits: [Visit] {
        visits.filter { $0.date >= seasonStart && $0.date <= seasonEnd }
    }
    private var archiveStart: Date { SeasonManager.startToArchive(settings: settings) }
    private var archiveLabel: String { SeasonManager.label(for: archiveStart) }
    private var currentSaved: Double { currentVisits.reduce(0) { $0 + $1.savedAmount } }

    var body: some View {
        List {
            // Laufende Saison
            Section {
                LabeledContent("season_current") { Text(currentLabel).bold() }
                LabeledContent("season_period") {
                    Text("\(seasonStart, format: .dateTime.day().month().year()) – \(seasonEnd, format: .dateTime.day().month().year())")
                        .font(.caption)
                }
                LabeledContent("season_ticket_price") {
                    Text(CurrencyFmt.string(settings.ticketPrice, fractionDigits: 2))
                }
                LabeledContent("season_saved") {
                    Text(CurrencyFmt.string(currentSaved, fractionDigits: 2))
                        .foregroundStyle(theme.success)
                }
                LabeledContent("season_visits") { Text("\(currentVisits.count)") }
            } header: {
                Text("season_current_header")
            }

            // Saison teilen
            Section {
                Button {
                    prepareShare(label: currentLabel, price: settings.ticketPrice,
                                 from: seasonStart, to: seasonEnd)
                } label: {
                    Label("share_season_action", systemImage: "square.and.arrow.up")
                }
                .disabled(currentVisits.isEmpty)
            } footer: {
                Text("share_season_hint")
            }

            // Abschließen
            Section {
                Button {
                    showConfirm = true
                } label: {
                    Label(String(format: NSLocalizedString("archive_ticket_season %@", comment: ""), archiveLabel),
                          systemImage: "archivebox.fill")
                }
            } footer: {
                Text(archiveStart < seasonStart ? "season_previous_archive_hint" : "season_archive_hint")
            }

            // Archiv
            if !archived.isEmpty {
                Section("season_archive_header") {
                    ForEach(archived) { s in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(s.label).font(.headline)
                                Spacer()
                                Text(s.isPaidOff ? "season_paid_off" : "season_not_paid_off")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background((s.isPaidOff ? Color.green : Color.orange).opacity(0.15),
                                                in: Capsule())
                                    .foregroundStyle(s.isPaidOff ? .green : .orange)
                            }
                            HStack(spacing: 14) {
                                miniStat("season_ticket_price",
                                         CurrencyFmt.string(s.ticketPrice, fractionDigits: 0))
                                miniStat("season_saved",
                                         CurrencyFmt.string(s.savedTotal, fractionDigits: 0))
                                miniStat("season_visits", "\(s.visitCount)")
                            }
                            Text(s.isPaidOff
                                 ? String(format: NSLocalizedString("season_balance_plus %@", comment: ""),
                                          CurrencyFmt.string(s.balance, fractionDigits: 2))
                                 : String(format: NSLocalizedString("season_balance_minus %@", comment: ""),
                                          CurrencyFmt.string(abs(s.balance), fractionDigits: 2)))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                        .swipeActions {
                            Button(role: .destructive) {
                                SeasonManager.remove(s)
                                archived = SeasonManager.archived()
                            } label: { Label("delete", systemImage: "trash") }
                            Button {
                                prepareShare(label: s.label, price: s.ticketPrice,
                                             from: s.start, to: s.end)
                            } label: { Label("share", systemImage: "square.and.arrow.up") }
                            .tint(.blue)
                        }
                    }
                }
            }
        }
        .navigationTitle("season_nav_title")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { archived = SeasonManager.archived() }
        .confirmationDialog("season_archive_action", isPresented: $showConfirm, titleVisibility: .visible) {
            Button("season_archive_confirm") {
                justArchived = SeasonManager.archiveCurrentSeason(
                    visits: visits, settings: settings, newPrice: 0)
                archived = SeasonManager.archived()
                showTariffPicker = true
            }
            Button("cancel", role: .cancel) {}
        } message: {
            Text(String(format: NSLocalizedString("season_archive_confirm_msg %@", comment: ""), archiveLabel))
        }
        .sheet(isPresented: $showTariffPicker) { TariffPickerView() }
        .sheet(item: $shareData) { data in
            NavigationStack {
                SeasonCardStudioView(data: data)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("done") { shareData = nil }
                        }
                    }
            }
        }
    }

    /// Vorschau der Karte mit Teilen-Knopf – man sieht vorher, was verschickt wird.
    /// Bereitet die Karte vor: Fotos der Saison sammeln, Auswertung bauen.
    /// Das Setzen von `shareData` öffnet das Studio (sheet(item:)).
    private func prepareShare(label: String, price: Double, from: Date, to: Date) {
        shareData = SeasonShareData.build(label: label, ticketPrice: price,
                                          visits: visits, from: from, to: to)
    }

    private func miniStat(_ label: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.subheadline.weight(.medium))
        }
    }
}
