import BetterGuestsUI
import MapKit
import SwiftUI

struct TripSpot: Identifiable {
    let booking: Booking
    let latitude: Double
    let longitude: Double
    let coverURL: URL?

    var id: String { booking.id }
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }

    init?(booking: Booking, listing: Listing?) {
        guard let listing,
              let latitude = listing.location.latitude,
              let longitude = listing.location.longitude,
              latitude != 0 || longitude != 0 else { return nil }
        self.booking = booking
        self.latitude = latitude
        self.longitude = longitude
        coverURL = listing.cardPhotoURLs.first
    }
}

enum TripFraming {
    private static let singleSpotDegrees = 0.8
    private static let breathingRoom = 1.5
    private static let widestLatitude = 120.0
    private static let widestLongitude = 300.0

    static let overview = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 38, longitude: -96),
        span: MKCoordinateSpan(latitudeDelta: 45, longitudeDelta: 60)
    )

    static func region(for spots: [TripSpot]) -> MKCoordinateRegion {
        let latitudes = spots.map(\.latitude)
        let longitudes = spots.map(\.longitude)
        guard let south = latitudes.min(), let north = latitudes.max(),
              let west = longitudes.min(), let east = longitudes.max() else { return overview }
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (south + north) / 2, longitude: (west + east) / 2),
            span: MKCoordinateSpan(
                latitudeDelta: min(max((north - south) * breathingRoom, singleSpotDegrees), widestLatitude),
                longitudeDelta: min(max((east - west) * breathingRoom, singleSpotDegrees), widestLongitude)
            )
        )
    }
}

struct TripMap: View {
    let spots: [TripSpot]
    let coveredHeight: CGFloat
    let open: (Booking) -> Void

    @State private var camera = MapCameraPosition.region(TripFraming.overview)
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        Map(position: $camera) {
            ForEach(Array(spots.enumerated()), id: \.element.id) { index, spot in
                Annotation(spot.booking.listingTitle, coordinate: spot.coordinate) {
                    pin(spot, tilt: index.isMultiple(of: 2) ? -8 : 8)
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .safeAreaPadding(.bottom, coveredHeight)
        .overlay(alignment: .topTrailing) { showAllButton }
        .onChange(of: spots.map(\.id), initial: true) { showAll() }
    }

    private func pin(_ spot: TripSpot, tilt: Double) -> some View {
        Button {
            open(spot.booking)
        } label: {
            CoverThumb(url: spot.coverURL, side: 44, radius: 12)
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(.white, lineWidth: 2.5)
                }
                .rotationEffect(.degrees(tilt))
                .shadow(color: .black.opacity(0.22), radius: 6, y: 3)
        }
        .buttonStyle(BGPressStyle())
        .accessibilityLabel("Open your \(spot.booking.listingTitle) trip, \(spot.booking.dateRange)")
    }

    private var showAllButton: some View {
        Button(action: showAll) {
            Image(systemName: "scope")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(spots.isEmpty ? BGColor.ink3 : BGColor.ink)
                .frame(width: 44, height: 44)
                .background(BGColor.card, in: Circle())
                .shadow(color: .black.opacity(0.14), radius: 8, y: 3)
        }
        .buttonStyle(BGPressStyle())
        .disabled(spots.isEmpty)
        .padding(16)
        .accessibilityLabel("Show all trips")
    }

    private func showAll() {
        guard !spots.isEmpty else { return }
        withAnimation(reducesMotion ? nil : .easeInOut(duration: 0.9)) {
            camera = .region(TripFraming.region(for: spots))
        }
    }
}
