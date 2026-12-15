//
//  Geocoder.swift
//  FreizeitPass
//
//  Adresse -> Koordinaten (CLGeocoder). Für einzelne Einrichtungen (Button in
//  der Bearbeiten-Maske) und Massen-Geocoding (Einstellungen).
//

import Foundation
internal import CoreLocation
import SwiftData

enum GeoCoder {
    private static let geocoder = CLGeocoder()

    /// Liefert Koordinaten für eine Adresse (nil wenn nicht auffindbar).
    static func coordinates(for address: String) async -> CLLocationCoordinate2D? {
        guard !address.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        do {
            let placemarks = try await geocoder.geocodeAddressString(address + ", Österreich")
            return placemarks.first?.location?.coordinate
        } catch {
            return nil
        }
    }

    /// Massen-Geocoding: füllt fehlende Koordinaten aller Facilities.
    /// onProgress meldet (erledigt, gesamt, Name, Erfolg) pro Eintrag.
    @MainActor
    static func fillMissing(in facilities: [Facility],
                            context: ModelContext,
                            onProgress: @escaping (Int, Int, String, Bool) -> Void) async {
        let pending = facilities.filter { !$0.hasCoordinates && !$0.address.isEmpty }
        let total = pending.count
        var done = 0
        for f in pending {
            var success = false
            if let c = await coordinates(for: f.address) {
                f.latitude = c.latitude
                f.longitude = c.longitude
                success = true
            }
            done += 1
            onProgress(done, total, f.name, success)
            // Apple drosselt Geocoding -> kleine Pause, um Fehler zu vermeiden
            try? await Task.sleep(nanoseconds: 600_000_000)
        }
        try? context.save()
    }
}
