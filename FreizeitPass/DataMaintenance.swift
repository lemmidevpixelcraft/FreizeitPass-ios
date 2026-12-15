//
//  DataMaintenance.swift
//  FreizeitPass
//
//  Entfernt doppelte Einträge, die durch die CloudKit-Synchronisierung
//  entstehen können.
//
//  Warum das nötig ist: Nach einer Neuinstallation ist der lokale Speicher
//  zunächst leer, also werden die eingebauten Einrichtungen angelegt.
//  Kurz darauf lädt CloudKit die früher synchronisierten Einträge herunter –
//  jede Einrichtung existiert dann zweimal. Diese Bereinigung führt sie
//  wieder zusammen, ohne Besuche zu verlieren.
//

import Foundation
import SwiftData

enum DataMaintenance {

    /// Führt doppelte Einrichtungen und Ticket-Profile zusammen.
    /// Gibt zurück, wie viele Einträge entfernt wurden.
    @MainActor
    @discardableResult
    static func deduplicate(_ context: ModelContext) -> Int {
        var removed = 0
        removed += deduplicateFacilities(context)
        removed += deduplicateProfiles(context)
        if removed > 0 { try? context.save() }
        return removed
    }

    // MARK: - Einrichtungen

    @MainActor
    private static func deduplicateFacilities(_ context: ModelContext) -> Int {
        let all = (try? context.fetch(FetchDescriptor<Facility>())) ?? []
        guard all.count > 1 else { return 0 }

        // Nach stabilem Schlüssel gruppieren
        var groups: [String: [Facility]] = [:]
        for f in all {
            let key = (f.seedKey.isEmpty ? f.name : f.seedKey)
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            guard !key.isEmpty else { continue }
            groups[key, default: []].append(f)
        }

        // Zweiter Schlüssel: gleicher Ort UND gleiche Kategorie.
        // Fängt umbenannte Einträge ab (alter Seed-Name vs. neuer JSON-Name),
        // die über den Namen nicht mehr zusammenfinden.
        for f in all where !f.isUserAdded && f.hasCoordinates {
            let placeKey = String(format: "%.4f|%.4f|%@", f.latitude, f.longitude, f.categoryRaw)
            groups[placeKey, default: []].append(f)
        }
        // Einträge, die in mehreren Gruppen stecken, nur einmal behandeln
        var handled = Set<PersistentIdentifier>()

        var removed = 0
        for (_, list) in groups where list.count > 1 {
            let fresh = list.filter { !handled.contains($0.persistentModelID) }
            guard fresh.count > 1 else { continue }
            for f in fresh { handled.insert(f.persistentModelID) }
            // Den besten Eintrag behalten:
            //  1. der mit den meisten Besuchen (Historie darf nicht verloren gehen)
            //  2. dann ein vom Nutzer bearbeiteter
            //  3. dann einer mit Foto
            let keeper = fresh.sorted { a, b in
                if a.visitsArray.count != b.visitsArray.count {
                    return a.visitsArray.count > b.visitsArray.count
                }
                if a.isUserEdited != b.isUserEdited { return a.isUserEdited }
                if (a.photoData != nil) != (b.photoData != nil) { return a.photoData != nil }
                return a.name < b.name
            }.first!

            for dup in fresh where dup !== keeper {
                // Besuche des Duplikats auf den behaltenen Eintrag umhängen,
                // damit keine erfasste Historie verschwindet.
                for visit in dup.visitsArray {
                    visit.facility = keeper
                }
                // Eigenes Foto übernehmen, falls der behaltene keines hat.
                if keeper.photoData == nil, let photo = dup.photoData {
                    keeper.photoData = photo
                }
                keeper.isFavorite = keeper.isFavorite || dup.isFavorite
                context.delete(dup)
                removed += 1
            }
        }
        return removed
    }

    // MARK: - Veraltete eingebaute Einträge

    /// Entfernt eingebaute Einrichtungen, die es im aktuellen Seed nicht mehr gibt
    /// (z. B. umbenannte oder ersetzte Einträge). Läuft nur einmal je Seed-Version.
    ///
    /// Geschützt bleiben: selbst angelegte Einrichtungen, vom Nutzer geänderte
    /// und solche mit erfassten Besuchen – dort wäre ein Verlust nicht hinnehmbar.
    @MainActor
    @discardableResult
    static func removeObsoleteSeedEntries(_ context: ModelContext,
                                          currentNames: Set<String>,
                                          seedVersion: Int) -> Int {
        let key = "obsoleteCleanupVersion"
        guard UserDefaults.standard.integer(forKey: key) < seedVersion else { return 0 }

        let all = (try? context.fetch(FetchDescriptor<Facility>())) ?? []
        var removed = 0
        for f in all {
            guard !f.isUserAdded, !f.isUserEdited, !f.isFavorite, f.visitsArray.isEmpty else { continue }
            let name = f.seedKey.isEmpty ? f.name : f.seedKey
            if !currentNames.contains(name) {
                context.delete(f)
                removed += 1
            }
        }
        if removed > 0 { try? context.save() }
        UserDefaults.standard.set(seedVersion, forKey: key)
        return removed
    }

    // MARK: - Ticket-Profile

    @MainActor
    private static func deduplicateProfiles(_ context: ModelContext) -> Int {
        let all = (try? context.fetch(FetchDescriptor<TicketProfile>())) ?? []
        guard all.count > 1 else { return 0 }

        var seen: [String: TicketProfile] = [:]
        var removed = 0
        for p in all.sorted(by: { $0.createdAt < $1.createdAt }) {
            let key = p.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty else { continue }
            if seen[key] != nil {
                context.delete(p)
                removed += 1
            } else {
                seen[key] = p
            }
        }
        return removed
    }
}
