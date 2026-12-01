import BetterGuestsUI
import CoreLocation
import MapKit
import SwiftUI

extension Listing {
    var coordinate: CLLocationCoordinate2D? {
        guard let latitude = location.latitude, let longitude = location.longitude,
              latitude != 0 || longitude != 0 else { return nil }
        let point = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        return CLLocationCoordinate2DIsValid(point) ? point : nil
    }
}

extension NearbyPlace {
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }
}

enum MapPalette {
    static let route = Color(red: 47 / 255, green: 111 / 255, blue: 237 / 255)
}

enum Miles {
    private static let kilometersPerMile = 1.609344

    static func format(kilometers: Double) -> String {
        let miles = kilometers / kilometersPerMile
        guard miles >= 0.1 else { return "Nearby" }
        let digits = miles < 10 ? 1 : 0
        return "\(miles.formatted(.number.precision(.fractionLength(digits)))) mi"
    }
}

struct HouseMarker: View {
    var body: some View {
        Image(systemName: "house.fill")
            .font(.system(size: 18, weight: .medium))
            .foregroundStyle(BGColor.onPrimary)
            .frame(width: 44, height: 44)
            .background(BGColor.primary, in: Circle())
            .shadow(color: .black.opacity(0.2), radius: 10, y: 6)
            .accessibilityHidden(true)
    }
}

struct MapPill: View {
    let title: String
    var systemImage: String?

    var body: some View {
        HStack(spacing: 8) {
            if let systemImage { Image(systemName: systemImage).font(.system(size: 13, weight: .semibold)) }
            Text(title).font(BGFont.sans(14, weight: .medium))
        }
        .foregroundStyle(BGColor.ink)
        .padding(.horizontal, 18)
        .frame(height: 44)
        .background(BGColor.card, in: Capsule())
        .shadow(color: .black.opacity(0.14), radius: 12, y: 6)
        .contentShape(Capsule())
    }
}
