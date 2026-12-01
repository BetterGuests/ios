import MapKit

struct Destination {
    let latitudes: ClosedRange<Double>
    let longitudes: ClosedRange<Double>
    private let pattern: String

    static let smokyMountains = Destination(
        latitudes: 35.35...36,
        longitudes: -84.05...(-82.9),
        pattern: #"^(?:the )?(?:great )?smok(?:(?:ys|ies|eys)|(?:y|ey|ie) (?:m(?:ou?|uo)[a-z]*|mtns?|mts?))(?: national park)?(?: (?:tn|tennessee|nc|north carolina))?$"#
    )

    private static let all = [smokyMountains]

    static func named(_ query: String) -> Destination? {
        let words = query.lowercased()
            .split { !("a"..."z").contains($0) }
            .joined(separator: " ")
        return all.first { words.range(of: $0.pattern, options: .regularExpression) != nil }
    }

    func holds(_ listing: Listing) -> Bool {
        guard let latitude = listing.location.latitude,
              let longitude = listing.location.longitude else { return false }
        return latitudes.contains(latitude) && longitudes.contains(longitude)
    }

    var region: MKCoordinateRegion {
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(
                latitude: (latitudes.lowerBound + latitudes.upperBound) / 2,
                longitude: (longitudes.lowerBound + longitudes.upperBound) / 2
            ),
            span: MKCoordinateSpan(
                latitudeDelta: latitudes.upperBound - latitudes.lowerBound,
                longitudeDelta: longitudes.upperBound - longitudes.lowerBound
            )
        )
    }
}
