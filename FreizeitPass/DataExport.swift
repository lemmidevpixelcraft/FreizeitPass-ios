//
//  DataExport.swift
//  FreizeitPass
//
//  Export der eigenen Daten – als Absicherung und zum Weiterverarbeiten.
//
//  Warum zwei Formate:
//   • CSV lässt sich direkt in Excel oder Numbers öffnen. Es enthält die
//     Historie (Besuche und Bonus-Nutzungen) in einer flachen Tabelle.
//   • JSON enthält ALLES inklusive Profilen, Ausflügen und archivierten
//     Saisonen – gedacht als vollständige Sicherung.
//
//  Fotos werden bewusst NICHT exportiert: Sie würden die Dateien enorm
//  aufblähen und lassen sich in einer Tabelle ohnehin nicht darstellen.
//

import SwiftUI
import SwiftData

enum DataExport {

    // MARK: - Gemeinsames

    private static var dateFormatter: DateFormatter {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }

    private static func writeTemp(_ text: String, filename: String) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    private static func stamp() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    // MARK: - CSV

    /// Ein Feld für CSV aufbereiten (Semikolon-getrennt, Excel-freundlich).
    private static func csv(_ value: String) -> String {
        let cleaned = value.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(cleaned)\""
    }

    private static func csv(_ value: Double) -> String {
        // Komma als Dezimaltrennzeichen – so erwartet es Excel im deutschen Raum
        String(format: "%.2f", value).replacingOccurrences(of: ".", with: ",")
    }

    /// Besuche und Bonus-Nutzungen als Tabelle.
    static func makeCSV(visits: [Visit], bonusVisits: [BonusVisit]) -> URL? {
        let df = dateFormatter
        var lines: [String] = []
        lines.append([
            "Typ", "Datum", "Name", "Kategorie", "Ersparnis", "Begleitung/Notiz", "Eintrittsersparnis", "Parkersparnis"
        ].joined(separator: ";"))

        for v in visits.sorted(by: { $0.date < $1.date }) {
            lines.append([
                csv("Besuch"),
                csv(df.string(from: v.date)),
                csv(v.facility?.name ?? ""),
                csv(v.facility?.categoryRaw ?? ""),
                csv(v.savedAmount),
                csv(v.companions),
                csv(v.admissionSavedAmount),
                csv(v.effectiveParkingSavedAmount)
            ].joined(separator: ";"))
        }

        for b in bonusVisits.sorted(by: { $0.date < $1.date }) {
            lines.append([
                csv("Bonuspartner"),
                csv(df.string(from: b.date)),
                csv(b.partnerName),
                csv("Bonus"),
                csv(b.savedAmount),
                csv(b.note),
                csv(0),
                csv(0)
            ].joined(separator: ";"))
        }

        // BOM voranstellen, damit Excel Umlaute korrekt darstellt
        let text = "\u{FEFF}" + lines.joined(separator: "\n")
        return writeTemp(text, filename: "FreizeitPass-Historie-\(stamp()).csv")
    }

    // MARK: - JSON

    /// Vollständige Sicherung aller eigenen Daten.
    static func makeJSON(visits: [Visit],
                         bonusVisits: [BonusVisit],
                         trips: [Trip],
                         profiles: [TicketProfile],
                         settings: AppSettings,
                         facilities: [Facility] = []) -> URL? {
        let df = dateFormatter

        let visitsOut: [[String: Any]] = visits.sorted { $0.date < $1.date }.map { v in
            [
                "datum": df.string(from: v.date),
                "einrichtung": v.facility?.name ?? "",
                "kategorie": v.facility?.categoryRaw ?? "",
                "ersparnis": v.savedAmount,
                "eintrittsersparnis": v.admissionSavedAmount,
                "parkersparnis": v.effectiveParkingSavedAmount,
                "profilErsparnisse": v.profileSavings,
                "begleitung": v.companions,
                "profile": v.profileNames,
                "hatFoto": v.photoData != nil
            ]
        }

        let bonusOut: [[String: Any]] = bonusVisits.sorted { $0.date < $1.date }.map { b in
            [
                "datum": df.string(from: b.date),
                "partner": b.partnerName,
                "ersparnis": b.savedAmount,
                "notiz": b.note,
                "hatFoto": b.photoData != nil
            ]
        }

        let tripsOut: [[String: Any]] = trips.sorted { $0.date < $1.date }.map { t in
            [
                "datum": df.string(from: t.date),
                "einrichtung": t.facilityName,
                "kategorie": t.categoryRaw,
                "notiz": t.note
            ]
        }

        let profilesOut: [[String: Any]] = profiles.sorted { $0.sortIndex < $1.sortIndex }.map { p in
            [
                "name": p.name,
                "ticketpreis": p.price,
                "gruppe": p.audienceRaw
            ]
        }

        let seasonsOut: [[String: Any]] = SeasonManager.archived().map { s in
            [
                "saison": s.label,
                "ticketpreis": s.ticketPrice,
                "gespart": s.savedTotal,
                "besuche": s.visitCount,
                "von": df.string(from: s.start),
                "bis": df.string(from: s.end)
            ]
        }

        let seasonStart = SeasonManager.currentStartStored
        let root: [String: Any] = [
            "app": "FreizeitPass",
            "exportiertAm": df.string(from: Date()),
            "laufendeSaison": [
                "bezeichnung": SeasonManager.label(for: seasonStart),
                "beginn": df.string(from: seasonStart),
                "ticketpreis": settings.ticketPrice
            ],
            "besuche": visitsOut,
            "bonusNutzungen": bonusOut,
            "ausfluege": tripsOut,
            "ticketProfile": profilesOut,
            "archivierteSaisonen": seasonsOut,
            "favoriten": facilities.filter { $0.isFavorite }.map { $0.name }.sorted(),
            "bonusFavoriten": settings.bonusFavoriteNames.sorted()
        ]

        guard let data = try? JSONSerialization.data(
                withJSONObject: root,
                options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]),
              let text = String(data: data, encoding: .utf8)
        else { return nil }

        return writeTemp(text, filename: "FreizeitPass-Sicherung-\(stamp()).json")
    }
}

// MARK: - Ansicht

struct DataExportView: View {
    @EnvironmentObject var settings: AppSettings
    @Environment(\.theme) var theme
    @Query private var visits: [Visit]
    @Query private var bonusVisits: [BonusVisit]
    @Query private var trips: [Trip]
    @Query private var profiles: [TicketProfile]
    @Query private var facilities: [Facility]

    @State private var shareURL: URL?
    @State private var showShare = false
    @State private var failed = false

    var body: some View {
        List {
            Section {
                exportRow(icon: "tablecells", title: "export_csv_title",
                          subtitle: "export_csv_sub") {
                    DataExport.makeCSV(visits: visits, bonusVisits: bonusVisits)
                }
                exportRow(icon: "shippingbox", title: "export_json_title",
                          subtitle: "export_json_sub") {
                    DataExport.makeJSON(visits: visits, bonusVisits: bonusVisits,
                                        trips: trips, profiles: profiles, settings: settings, facilities: facilities)
                }
            } header: {
                Text("export_header")
            } footer: {
                Text("export_footer")
            }

            Section("export_contents_header") {
                contentRow("export_count_visits", visits.count)
                contentRow("export_count_bonus", bonusVisits.count)
                contentRow("export_count_trips", trips.count)
                contentRow("export_count_profiles", profiles.count)
            }
        }
        .navigationTitle("export_nav_title")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showShare) {
            if let shareURL { ShareSheet(items: [shareURL]) }
        }
        .alert("export_failed", isPresented: $failed) {
            Button("ok") {}
        } message: { Text("export_failed_msg") }
    }

    private func exportRow(icon: String, title: LocalizedStringKey,
                           subtitle: LocalizedStringKey,
                           make: @escaping () -> URL?) -> some View {
        Button {
            if let url = make() {
                shareURL = url
                showShare = true
            } else {
                failed = true
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.subheadline).foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(theme.heroRich, in: RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Image(systemName: "square.and.arrow.up").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func contentRow(_ label: LocalizedStringKey, _ count: Int) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text("\(count)").foregroundStyle(.secondary)
        }
        .font(.subheadline)
    }
}
