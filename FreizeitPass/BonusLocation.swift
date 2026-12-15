import Foundation
internal import CoreLocation

/// One branch of a bonus partner. The id stays stable when its address changes.
struct BonusLocation: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let address: String?
    let lat: Double?
    let lon: Double?

    var coordinate: CLLocationCoordinate2D? {
        guard let lat, let lon, lat.isFinite, lon.isFinite,
              (-90...90).contains(lat), (-180...180).contains(lon),
              lat != 0 || lon != 0 else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }
}
