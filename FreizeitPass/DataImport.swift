//
//  DataImport.swift
//  FreizeitPass
//
//  Wiederherstellung aus einer JSON-Sicherung.
//
//  Grundsätze:
//   • NICHTS wird überschrieben oder gelöscht. Es werden ausschließlich
//     fehlende Einträge ergänzt.
//   • Doppelte werden erkannt und übersprungen – ein zweiter Import
//     derselben Datei ändert also nichts.
//   • Vor dem Übernehmen wird angezeigt, was passieren wird.
//
//  Besuche werden über den Namen der Einrichtung zugeordnet. Existiert eine
//  Einrichtung nicht (mehr), wird der Besuch übersprungen und gemeldet –
//  lieber ein ehrlicher Hinweis als ein verwaister Eintrag.
//

import SwiftUI
import SwiftData
import UniformTypeIdentifiers

// MARK: - Vorschau

struct ImportSummary {
    var newVisits: [(date: Date, facility: String, amount: Double, companions: String, parking: Double, profiles: String, profileSavings: String)] = []
    var newBonus: [(date: Date, partner: String, amount: Double, note: String)] = []
    var newTrips: [(date: Date, facility: String, category: String, note: String)] = []
    var newProfiles: [(name: String, price: Double, audience: String)] = []
    var newSeasons: [ArchivedSeason] = []
    var newFavorites: [String] = []
    var newBonusFavorites: [String] = []

    var skippedExisting = 0        // schon vorhanden
    var skippedUnknownFacility: [String] = []   // Einrichtung nicht gefunden
    var exportDate: String = ""

    var totalNew: Int {
        newVisits.count + newBonus.count + newTrips.count
            + newProfiles.count + newSeasons.count + newFavorites.count + newBonusFavorites.count
    }
    var hasAnything: Bool { totalNew > 0 || skippedExisting > 0 }
}

enum DataImport {

    enum ImportError: LocalizedError {
        case unreadable, wrongFormat
        var errorDescription: String? {
            switch self {
            case .unreadable:  return NSLocalizedString("import_err_unreadable", comment: "")
            case .wrongFormat: return NSLocalizedString("import_err_format", comment: "")
            }
        }
    }

    private static var df: DateFormatter {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }

    /// Liest die Datei und ermittelt, was ergänzt würde – ohne etwas zu ändern.
    @MainActor
    static func preview(url: URL, context: ModelContext) throws -> ImportSummary {
        // Bei Dateien aus der Dateien-App ist ein Zugriffsrecht nötig
        let needsAccess = url.startAccessingSecurityScopedResource()
        defer { if needsAccess { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url) else { throw ImportError.unreadable }
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["app"] as? String == "FreizeitPass"
        else { throw ImportError.wrongFormat }

        var summary = ImportSummary()
        summary.exportDate = root["exportiertAm"] as? String ?? ""

        let facilities = (try? context.fetch(FetchDescriptor<Facility>())) ?? []
        let facilityByName = Dictionary(facilities.map { ($0.name.lowercased(), $0) },
                                        uniquingKeysWith: { a, _ in a })

        // Additive favorite restore; old backups without this key still work.
        for name in Set(root["favoriten"] as? [String] ?? []).sorted() {
            if let facility = facilityByName[name.lowercased()], !facility.isFavorite {
                summary.newFavorites.append(name)
            }
        }

        let favoriteKeys = Set((UserDefaults.standard.stringArray(forKey: "bonusFavoriteNames") ?? [])
            .map { AppSettings.bonusFavoriteKey($0) })
        var newFavoriteKeys = Set<String>()
        for name in root["bonusFavoriten"] as? [String] ?? [] {
            let key = AppSettings.bonusFavoriteKey(name)
            if !key.isEmpty && !favoriteKeys.contains(key) && newFavoriteKeys.insert(key).inserted {
                summary.newBonusFavorites.append(name)
            }
        }

        // --- Besuche ---
        let existingVisits = (try? context.fetch(FetchDescriptor<Visit>())) ?? []
        let visitKeys = Set(existingVisits.map { visitKey($0.facility?.name ?? "", $0.date, $0.savedAmount) })

        for raw in root["besuche"] as? [[String: Any]] ?? [] {
            guard let dateText = raw["datum"] as? String, let date = df.date(from: dateText),
                  let name = raw["einrichtung"] as? String, !name.isEmpty else { continue }
            let amount = raw["ersparnis"] as? Double ?? 0

            guard facilityByName[name.lowercased()] != nil else {
                if !summary.skippedUnknownFacility.contains(name) {
                    summary.skippedUnknownFacility.append(name)
                }
                continue
            }
            if visitKeys.contains(visitKey(name, date, amount)) {
                summary.skippedExisting += 1
            } else {
                summary.newVisits.append((date, name, amount, raw["begleitung"] as? String ?? "",
                                          VisitSavings.parking(total: amount, parking: raw["parkersparnis"] as? Double ?? 0),
                                          raw["profile"] as? String ?? "", raw["profilErsparnisse"] as? String ?? ""))
            }
        }

        // --- Bonus-Nutzungen ---
        let existingBonus = (try? context.fetch(FetchDescriptor<BonusVisit>())) ?? []
        let bonusKeys = Set(existingBonus.map { visitKey($0.partnerName, $0.date, $0.savedAmount) })

        for raw in root["bonusNutzungen"] as? [[String: Any]] ?? [] {
            guard let dateText = raw["datum"] as? String, let date = df.date(from: dateText),
                  let partner = raw["partner"] as? String, !partner.isEmpty else { continue }
            let amount = raw["ersparnis"] as? Double ?? 0
            if bonusKeys.contains(visitKey(partner, date, amount)) {
                summary.skippedExisting += 1
            } else {
                summary.newBonus.append((date, partner, amount, raw["notiz"] as? String ?? ""))
            }
        }

        // --- Ausflüge ---
        let existingTrips = (try? context.fetch(FetchDescriptor<Trip>())) ?? []
        let tripKeys = Set(existingTrips.map { "\($0.facilityName.lowercased())|\(df.string(from: $0.date))" })

        for raw in root["ausfluege"] as? [[String: Any]] ?? [] {
            guard let dateText = raw["datum"] as? String, let date = df.date(from: dateText),
                  let name = raw["einrichtung"] as? String, !name.isEmpty else { continue }
            if tripKeys.contains("\(name.lowercased())|\(dateText)") {
                summary.skippedExisting += 1
            } else {
                summary.newTrips.append((date, name,
                                         raw["kategorie"] as? String ?? "",
                                         raw["notiz"] as? String ?? ""))
            }
        }

        // --- Ticket-Profile ---
        let existingProfiles = (try? context.fetch(FetchDescriptor<TicketProfile>())) ?? []
        var profileNames = Set(existingProfiles.map { VisitSavings.normalizedProfileName($0.name).lowercased() })

        for raw in root["ticketProfile"] as? [[String: Any]] ?? [] {
            guard let rawName = raw["name"] as? String else { continue }
            let name = VisitSavings.normalizedProfileName(rawName)
            guard !name.isEmpty else { continue }
            if !profileNames.insert(name.lowercased()).inserted {
                summary.skippedExisting += 1
            } else {
                summary.newProfiles.append((name,
                                            raw["ticketpreis"] as? Double ?? 0,
                                            raw["gruppe"] as? String ?? ""))
            }
        }

        // --- Archivierte Saisonen ---
        let existingLabels = Set(SeasonManager.archived().map { $0.label })
        for raw in root["archivierteSaisonen"] as? [[String: Any]] ?? [] {
            guard let label = raw["saison"] as? String, !existingLabels.contains(label),
                  let vonText = raw["von"] as? String, let von = df.date(from: vonText),
                  let bisText = raw["bis"] as? String, let bis = df.date(from: bisText)
            else {
                if raw["saison"] is String { summary.skippedExisting += 1 }
                continue
            }
            summary.newSeasons.append(ArchivedSeason(
                label: label,
                ticketPrice: raw["ticketpreis"] as? Double ?? 0,
                start: von, end: bis,
                savedTotal: raw["gespart"] as? Double ?? 0,
                visitCount: raw["besuche"] as? Int ?? 0,
                archivedAt: Date()))
        }

        return summary
    }

    /// Übernimmt die zuvor ermittelten neuen Einträge.
    @MainActor
    static func apply(_ summary: ImportSummary, context: ModelContext, settings: AppSettings) {
        let facilities = (try? context.fetch(FetchDescriptor<Facility>())) ?? []
        let facilityByName = Dictionary(facilities.map { ($0.name.lowercased(), $0) },
                                        uniquingKeysWith: { a, _ in a })

        settings.addBonusFavorites(summary.newBonusFavorites)
        for name in summary.newFavorites { facilityByName[name.lowercased()]?.isFavorite = true }

        for v in summary.newVisits {
            guard let facility = facilityByName[v.facility.lowercased()] else { continue }
            let visit = Visit(date: v.date, companions: v.companions,
                              savedAmount: v.amount, facility: facility, parkingSavedAmount: v.parking)
            visit.profileNames = v.profiles
            visit.profileSavings = v.profileSavings
            context.insert(visit)
        }

        for b in summary.newBonus {
            context.insert(BonusVisit(partnerName: b.partner, date: b.date,
                                      savedAmount: b.amount, note: b.note))
        }

        for t in summary.newTrips {
            let trip = Trip(date: t.date, facilityName: t.facility)
            trip.categoryRaw = t.category
            trip.note = t.note
            context.insert(trip)
        }

        for p in summary.newProfiles {
            let profile = TicketProfile(name: p.name, price: p.price)
            profile.audienceRaw = p.audience
            context.insert(profile)
        }

        for s in summary.newSeasons {
            SeasonManager.addArchived(s)
        }

        try? context.save()
    }

    // MARK: - CSV

    /// Liest eine CSV-Datei im Format der Export-Funktion.
    /// Enthaelt nur Besuche und Bonus-Nutzungen - Ausfluege, Profile und
    /// Saisonen stehen ausschliesslich in der JSON-Sicherung.
    @MainActor
    static func previewCSV(url: URL, context: ModelContext) throws -> ImportSummary {
        let needsAccess = url.startAccessingSecurityScopedResource()
        defer { if needsAccess { url.stopAccessingSecurityScopedResource() } }

        var raw: String
        if let utf8 = try? String(contentsOf: url, encoding: .utf8) {
            raw = utf8
        } else if let latin = try? String(contentsOf: url, encoding: .isoLatin1) {
            raw = latin
        } else {
            throw ImportError.unreadable
        }

        // BOM entfernen (setzt der Export fuer Excel voran)
        raw = raw.replacingOccurrences(of: "\u{FEFF}", with: "")
        var rows = parseCSV(raw)
        guard !rows.isEmpty else { throw ImportError.wrongFormat }

        let header = rows[0].map { $0.lowercased().trimmingCharacters(in: .whitespaces) }
        guard header.count >= 5, header[0].contains("typ"), header[1].contains("datum")
        else { throw ImportError.wrongFormat }
        rows.removeFirst()

        var summary = ImportSummary()

        let facilities = (try? context.fetch(FetchDescriptor<Facility>())) ?? []
        let facilityByName = Dictionary(facilities.map { ($0.name.lowercased(), $0) },
                                        uniquingKeysWith: { a, _ in a })

        let existingVisits = (try? context.fetch(FetchDescriptor<Visit>())) ?? []
        let visitKeys = Set(existingVisits.map { visitKey($0.facility?.name ?? "", $0.date, $0.savedAmount) })
        let existingBonus = (try? context.fetch(FetchDescriptor<BonusVisit>())) ?? []
        let bonusKeys = Set(existingBonus.map { visitKey($0.partnerName, $0.date, $0.savedAmount) })

        for row in rows where row.count >= 5 {
            let type = row[0].trimmingCharacters(in: .whitespaces).lowercased()
            guard let date = df.date(from: row[1].trimmingCharacters(in: .whitespaces)) else { continue }
            let name = row[2].trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { continue }
            let amount = number(row[4])
            let note = row.count > 5 ? row[5] : ""
            var parking = 0.0
            if let parkingIndex = header.firstIndex(of: "parkersparnis"), parkingIndex < row.count {
                parking = number(row[parkingIndex])
            }

            if type.hasPrefix("bonus") {
                if bonusKeys.contains(visitKey(name, date, amount)) {
                    summary.skippedExisting += 1
                } else {
                    summary.newBonus.append((date, name, amount, note))
                }
            } else {
                guard facilityByName[name.lowercased()] != nil else {
                    if !summary.skippedUnknownFacility.contains(name) {
                        summary.skippedUnknownFacility.append(name)
                    }
                    continue
                }
                if visitKeys.contains(visitKey(name, date, amount)) {
                    summary.skippedExisting += 1
                } else {
                    summary.newVisits.append((date, name, amount, note, VisitSavings.parking(total: amount, parking: parking), "", ""))
                }
            }
        }
        return summary
    }

    /// Betrag lesen - akzeptiert "12,50" und "12.50".
    private static func number(_ field: String) -> Double {
        let cleaned = field.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "\u{20AC}", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: ".")
        return Double(cleaned) ?? 0
    }

    /// Einfacher CSV-Parser: erkennt das Trennzeichen, versteht Anfuehrungs-
    /// zeichen und doppelte Anfuehrungszeichen als Escape.
    private static func parseCSV(_ text: String) -> [[String]] {
        let firstLine = text.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? ""
        let separator: Character = firstLine.contains(";") ? ";" : ","

        var rows: [[String]] = []
        var field = ""
        var row: [String] = []
        var inQuotes = false
        var iterator = text.makeIterator()
        var pending: Character? = nil

        while let ch = pending ?? iterator.next() {
            pending = nil
            if inQuotes {
                if ch == "\"" {
                    if let next = iterator.next() {
                        if next == "\"" { field.append("\"") } else { inQuotes = false; pending = next }
                    } else { inQuotes = false }
                } else { field.append(ch) }
                continue
            }
            switch ch {
            case "\"": inQuotes = true
            case separator: row.append(field); field = ""
            case "\n":
                row.append(field); field = ""
                if row.contains(where: { !$0.isEmpty }) { rows.append(row) }
                row = []
            case "\r": break
            default: field.append(ch)
            }
        }
        row.append(field)
        if row.contains(where: { !$0.isEmpty }) { rows.append(row) }
        return rows
    }

    private static func visitKey(_ name: String, _ date: Date, _ amount: Double) -> String {
        "\(name.lowercased())|\(df.string(from: date))|\(String(format: "%.2f", amount))"
    }
}

// MARK: - Ansicht

struct DataImportView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.modelContext) private var context
    @Environment(\.theme) var theme
    @Environment(\.dismiss) private var dismiss

    @State private var showPicker = false
    @State private var summary: ImportSummary?
    @State private var errorText: String?
    @State private var showError = false
    @State private var done = false

    var body: some View {
        List {
            Section {
                Button {
                    showPicker = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "square.and.arrow.down")
                            .font(.subheadline).foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(theme.heroRich, in: RoundedRectangle(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("import_choose_file").font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                            Text("import_choose_sub").font(.caption).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } footer: {
                Text("import_footer")
            }

            if let summary {
                Section("import_preview_header") {
                    if !summary.exportDate.isEmpty {
                        row("import_from", summary.exportDate)
                    }
                    countRow("import_new_visits", summary.newVisits.count)
                    countRow("import_new_bonus", summary.newBonus.count)
                    countRow("import_new_trips", summary.newTrips.count)
                    countRow("import_new_profiles", summary.newProfiles.count)
                    countRow("import_new_seasons", summary.newSeasons.count)
                    countRow("import_new_favorites", summary.newFavorites.count)
                    countRow("import_new_bonus_favorites", summary.newBonusFavorites.count)
                    if summary.skippedExisting > 0 {
                        row("import_skipped", "\(summary.skippedExisting)")
                    }
                }

                if !summary.skippedUnknownFacility.isEmpty {
                    Section {
                        ForEach(summary.skippedUnknownFacility, id: \.self) { name in
                            Label(name, systemImage: "questionmark.circle")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    } header: {
                        Text("import_unknown_header")
                    } footer: {
                        Text("import_unknown_hint")
                    }
                }

                Section {
                    Button {
                        DataImport.apply(summary, context: context, settings: settings)
                        done = true
                    } label: {
                        Label("import_apply", systemImage: "checkmark.circle.fill")
                    }
                    .disabled(summary.totalNew == 0)
                }
            }
        }
        .navigationTitle("import_nav_title")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $showPicker,
                      allowedContentTypes: [.json, .commaSeparatedText, .plainText]) { result in
            switch result {
            case .success(let url):
                do {
                    // Format anhand der Endung wählen
                    if url.pathExtension.lowercased() == "csv" {
                        summary = try DataImport.previewCSV(url: url, context: context)
                    } else {
                        summary = try DataImport.preview(url: url, context: context)
                    }
                } catch {
                    errorText = error.localizedDescription
                    showError = true
                }
            case .failure(let error):
                errorText = error.localizedDescription
                showError = true
            }
        }
        .alert("import_error", isPresented: $showError) {
            Button("ok") {}
        } message: { Text(errorText ?? "") }
        .alert("import_done", isPresented: $done) {
            Button("ok") { dismiss() }
        } message: { Text("import_done_msg") }
    }

    private func row(_ label: LocalizedStringKey, _ value: String) -> some View {
        HStack { Text(label); Spacer(); Text(value).foregroundStyle(.secondary) }
            .font(.subheadline)
    }
    private func countRow(_ label: LocalizedStringKey, _ count: Int) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text("\(count)")
                .foregroundStyle(count > 0 ? theme.success : .secondary)
                .fontWeight(count > 0 ? .semibold : .regular)
        }
        .font(.subheadline)
    }
}
