import CoreLocation
import MapKit
import Observation

struct NearbyCategory {
    let id: String
    let keywords: [String]

    private static let minimumPartialLength = 3
    private static let all = [
        NearbyCategory(id: "drinks", keywords: [
            "drink", "drinks", "bar", "bars", "cocktail", "cocktails", "beer", "beers", "pub", "pubs",
            "happy hour", "nightlife", "taproom", "brewery",
        ]),
        NearbyCategory(id: "liquor", keywords: ["liquor", "alcohol", "wine", "liquor store"]),
        NearbyCategory(id: "coffee", keywords: ["coffee", "cafe", "cafes", "café", "espresso", "tea"]),
        NearbyCategory(id: "food", keywords: [
            "food", "restaurant", "restaurants", "eat", "breakfast", "brunch", "lunch", "dinner",
        ]),
        NearbyCategory(id: "groceries", keywords: ["grocery", "groceries", "supermarket"]),
        NearbyCategory(id: "pharmacy", keywords: ["pharmacy", "drugstore"]),
        NearbyCategory(id: "gas", keywords: ["gas", "gas station", "fuel", "petrol"]),
    ]

    static func matching(_ query: String) -> NearbyCategory? {
        let term = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !term.isEmpty else { return nil }
        return all.first { category in
            category.keywords.contains {
                $0 == term || (term.count >= minimumPartialLength && $0.hasPrefix(term))
            }
        }
    }
}

@MainActor
@Observable
final class NearbySearch {
    enum Status: Equatable {
        case idle, loading, done, failed
    }

    static let minimumQueryLength = 2
    private static let resultLimit = 6
    private static let radiusKilometers = 60.0
    private static let debounce = Duration.milliseconds(350)

    private(set) var status = Status.idle
    private(set) var results: [NearbyPlace] = []
    private(set) var usedCategory = false

    private let listingID: String
    private let origin: CLLocationCoordinate2D
    private let client: APIClient
    private var remembered: [String: (places: [NearbyPlace], usedCategory: Bool)] = [:]

    init(listingID: String, origin: CLLocationCoordinate2D, client: APIClient) {
        self.listingID = listingID
        self.origin = origin
        self.client = client
    }

    func run(_ query: String) async {
        let term = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard term.count >= Self.minimumQueryLength else {
            status = .idle
            results = []
            usedCategory = false
            return
        }
        if let known = remembered[term] {
            show(known.places, usedCategory: known.usedCategory)
            return
        }
        status = .loading
        do {
            try await Task.sleep(for: Self.debounce)
            let found = try await find(term)
            try Task.checkCancellation()
            remembered[term] = found
            show(found.places, usedCategory: found.usedCategory)
        } catch {
            guard !Task.isCancelled else { return }
            results = []
            status = .failed
        }
    }

    private func show(_ places: [NearbyPlace], usedCategory: Bool) {
        results = places
        self.usedCategory = usedCategory
        status = .done
    }

    private func find(_ term: String) async throws -> (places: [NearbyPlace], usedCategory: Bool) {
        guard let category = NearbyCategory.matching(term) else {
            return (try await byName(term), false)
        }
        var fromServer: [NearbyPlace] = []
        var serverFailure: Error?
        do {
            fromServer = try await client.nearby(listingID: listingID, category: category.id)
        } catch {
            serverFailure = error
        }
        if fromServer.count >= Self.resultLimit {
            return (Array(fromServer.prefix(Self.resultLimit)), true)
        }
        do {
            let merged = Self.distinct(fromServer + (try await byName(term)))
            return (merged, !fromServer.isEmpty)
        } catch {
            if serverFailure != nil { throw error }
            return (Self.distinct(fromServer), !fromServer.isEmpty)
        }
    }

    private static func distinct(_ places: [NearbyPlace]) -> [NearbyPlace] {
        var seen = Set<String>()
        return Array(places.filter { seen.insert($0.name.lowercased()).inserted }.prefix(resultLimit))
    }

    private func byName(_ term: String) async throws -> [NearbyPlace] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = term
        request.region = MKCoordinateRegion(
            center: origin,
            latitudinalMeters: Self.radiusKilometers * 1000,
            longitudinalMeters: Self.radiusKilometers * 1000
        )
        let items: [MKMapItem]
        do {
            items = try await MKLocalSearch(request: request).start().mapItems
        } catch let error as MKError where error.code == .placemarkNotFound {
            return []
        }
        let home = CLLocation(latitude: origin.latitude, longitude: origin.longitude)
        let places = items.map { item in
            let point = item.placemark.coordinate
            let meters = home.distance(from: CLLocation(latitude: point.latitude, longitude: point.longitude))
            let name = item.name ?? "Unnamed place"
            return NearbyPlace(
                id: "\(name)-\(point.latitude)-\(point.longitude)",
                name: name,
                detail: [item.placemark.thoroughfare, item.placemark.locality].compactMap { $0 }.joined(separator: " · "),
                lat: point.latitude,
                lon: point.longitude,
                distanceKm: meters / 1000
            )
        }
        let near = places.filter { $0.distanceKm <= Self.radiusKilometers }.sorted { $0.distanceKm < $1.distanceKm }
        return Array(near.prefix(Self.resultLimit))
    }
}
