import CoreGraphics
import CoreLocation
import MapKit

struct MapPoint {
    let id: String
    let screen: CGPoint
    let coordinate: CLLocationCoordinate2D
}

struct MapCluster: Identifiable {
    private(set) var ids: [String]
    private(set) var screen: CGPoint
    private(set) var latitude: Double
    private(set) var longitude: Double

    private static let radius: CGFloat = 48
    private static let countCap = 99

    var id: String { ids.sorted().joined(separator: "|") }
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
    var label: String { ids.count > Self.countCap ? "\(Self.countCap)+" : "\(ids.count)" }

    private init(_ point: MapPoint) {
        ids = [point.id]
        screen = point.screen
        latitude = point.coordinate.latitude
        longitude = point.coordinate.longitude
    }

    private mutating func absorb(_ point: MapPoint) {
        let size = Double(ids.count)
        ids.append(point.id)
        screen = CGPoint(
            x: (screen.x * size + point.screen.x) / (size + 1),
            y: (screen.y * size + point.screen.y) / (size + 1)
        )
        latitude = (latitude * size + point.coordinate.latitude) / (size + 1)
        longitude = (longitude * size + point.coordinate.longitude) / (size + 1)
    }

    static func group(_ points: [MapPoint]) -> [MapCluster] {
        points.reduce(into: []) { groups, point in
            let home = groups.firstIndex {
                hypot($0.screen.x - point.screen.x, $0.screen.y - point.screen.y) <= radius
            }
            if let home {
                groups[home].absorb(point)
            } else {
                groups.append(MapCluster(point))
            }
        }
    }
}

extension MKCoordinateRegion {
    private static let minimumSpan = 0.04
    private static let breathingRoom = 1.5

    init?(framing coordinates: [CLLocationCoordinate2D]) {
        let latitudes = coordinates.map(\.latitude)
        let longitudes = coordinates.map(\.longitude)
        guard let south = latitudes.min(), let north = latitudes.max(),
              let west = longitudes.min(), let east = longitudes.max() else { return nil }
        self.init(
            center: CLLocationCoordinate2D(latitude: (south + north) / 2, longitude: (west + east) / 2),
            span: MKCoordinateSpan(
                latitudeDelta: min(max((north - south) * Self.breathingRoom, Self.minimumSpan), 150),
                longitudeDelta: min(max((east - west) * Self.breathingRoom, Self.minimumSpan), 300)
            )
        )
    }
}
