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
    private static let streetSpanMeters = 6_000.0

    static let withoutTrips = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 38, longitude: -96),
        span: MKCoordinateSpan(latitudeDelta: 45, longitudeDelta: 60)
    )

    static func region(for spot: TripSpot) -> MKCoordinateRegion {
        MKCoordinateRegion(
            center: spot.coordinate,
            latitudinalMeters: streetSpanMeters,
            longitudinalMeters: streetSpanMeters
        )
    }
}

struct TripMap: UIViewRepresentable {
    let spots: [TripSpot]
    let coveredHeight: CGFloat
    let open: (Booking) -> Void

    func makeCoordinator() -> TripMapCoordinator {
        TripMapCoordinator(open: open)
    }

    func makeUIView(context: Context) -> TripMapView {
        let map = TripMapView()
        map.delegate = context.coordinator
        return map
    }

    func updateUIView(_ map: TripMapView, context: Context) {
        context.coordinator.open = open
        map.layoutMargins = UIEdgeInsets(top: 0, left: 8, bottom: coveredHeight, right: 8)
        map.show(spots, animated: !context.environment.accessibilityReduceMotion)
    }
}

final class TripMapView: MKMapView {
    private var focus: TripSpot?
    private var framedID: String?
    private var animatesFraming = true

    override init(frame: CGRect) {
        super.init(frame: frame)
        let configuration = MKStandardMapConfiguration()
        configuration.pointOfInterestFilter = .excludingAll
        configuration.showsTraffic = true
        preferredConfiguration = configuration
        showsCompass = false
        region = TripFraming.withoutTrips
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        frameFocus()
    }

    func show(_ spots: [TripSpot], animated: Bool) {
        let shown = annotations.compactMap { $0 as? TripAnnotation }
        if Set(shown.map(\.spot.id)) != Set(spots.map(\.id)) {
            removeAnnotations(shown)
            addAnnotations(spots.enumerated().map { index, spot in
                TripAnnotation(spot: spot, tilt: index.isMultiple(of: 2) ? -8 : 8)
            })
        }
        focus = spots.first
        animatesFraming = animated
        frameFocus()
    }

    private func frameFocus() {
        guard let focus, focus.id != framedID, !bounds.isEmpty else { return }
        framedID = focus.id
        setRegion(TripFraming.region(for: focus), animated: animatesFraming)
    }
}

final class TripAnnotation: NSObject, MKAnnotation {
    let spot: TripSpot
    let tilt: Double

    var coordinate: CLLocationCoordinate2D { spot.coordinate }

    init(spot: TripSpot, tilt: Double) {
        self.spot = spot
        self.tilt = tilt
    }
}

final class TripMapCoordinator: NSObject, MKMapViewDelegate {
    private static let pinSide: CGFloat = 44

    var open: (Booking) -> Void

    init(open: @escaping (Booking) -> Void) {
        self.open = open
    }

    func mapView(_ mapView: MKMapView, viewFor annotation: any MKAnnotation) -> MKAnnotationView? {
        guard let trip = annotation as? TripAnnotation else { return nil }
        let view = MKAnnotationView(annotation: trip, reuseIdentifier: nil)
        view.frame = CGRect(x: 0, y: 0, width: Self.pinSide, height: Self.pinSide)
        view.displayPriority = .required
        let pin = UIHostingConfiguration {
            TripPin(coverURL: trip.spot.coverURL, side: Self.pinSide, tilt: trip.tilt)
        }
        .margins(.all, 0)
        .makeContentView()
        pin.frame = view.bounds
        pin.isUserInteractionEnabled = false
        view.addSubview(pin)
        view.isAccessibilityElement = true
        view.accessibilityTraits = .button
        view.accessibilityLabel = "Open your \(trip.spot.booking.listingTitle) trip, \(trip.spot.booking.dateRange)"
        return view
    }

    func mapView(_ mapView: MKMapView, didSelect annotation: any MKAnnotation) {
        guard let trip = annotation as? TripAnnotation else { return }
        mapView.deselectAnnotation(annotation, animated: false)
        open(trip.spot.booking)
    }
}

private struct TripPin: View {
    let coverURL: URL?
    let side: CGFloat
    let tilt: Double

    var body: some View {
        CoverThumb(url: coverURL, side: side, radius: 12)
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.white, lineWidth: 2.5)
            }
            .rotationEffect(.degrees(tilt))
            .shadow(color: .black.opacity(0.22), radius: 6, y: 3)
            .ignoresSafeArea()
    }
}
