//
//  LocationManager.swift
//  FreizeitPass
//
//  Standortabfrage (When-In-Use) für Entfernungsanzeige.
//  Braucht Info.plist-Key: NSLocationWhenInUseUsageDescription
//

import Foundation
internal import CoreLocation
import Combine

@MainActor
final class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    @Published var current: CLLocation?
    @Published var authorized: Bool = false
    @Published var authStatus: CLAuthorizationStatus = .notDetermined
    @Published var cityName: String?          // Ortsname (reverse-geocoded)
    @Published var isUpdating: Bool = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        authStatus = manager.authorizationStatus
        authorized = manager.authorizationStatus == .authorizedWhenInUse
            || manager.authorizationStatus == .authorizedAlways
    }

    func request() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            isUpdating = true
            manager.requestLocation()
        default:
            break
        }
    }

    /// Manuelles Standort-Update (Button im Leistungen-Tab)
    func refresh() {
        isUpdating = true
        request()
        // Falls schon autorisiert, direkt neu anfordern
        if authorized { manager.requestLocation() }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        Task { @MainActor in
            authStatus = m.authorizationStatus
            authorized = m.authorizationStatus == .authorizedWhenInUse || m.authorizationStatus == .authorizedAlways
            if authorized { isUpdating = true; m.requestLocation() }
        }
    }

    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations locs: [CLLocation]) {
        Task { @MainActor in
            current = locs.last
            isUpdating = false
            if let loc = locs.last { await reverseGeocode(loc) }
        }
    }

    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in isUpdating = false }
    }

    // Ortsnamen aus Koordinaten ermitteln
    private func reverseGeocode(_ location: CLLocation) async {
        do {
            let placemarks = try await geocoder.reverseGeocodeLocation(location)
            if let p = placemarks.first {
                cityName = p.locality ?? p.subAdministrativeArea ?? p.administrativeArea
            }
        } catch {
            // Ortsname bleibt dann einfach leer
        }
    }

    /// Entfernung in km zu einer Koordinate, oder nil wenn kein Standort
    func distanceKm(to lat: Double, _ lon: Double) -> Double? {
        guard let current else { return nil }
        let target = CLLocation(latitude: lat, longitude: lon)
        return current.distance(from: target) / 1000.0
    }

    static func formatKm(_ km: Double) -> String {
        if km < 1 { return String(format: "%.0f m", km * 1000) }
        if km < 10 { return String(format: "%.1f km", km) }
        return String(format: "%.0f km", km)
    }
}
