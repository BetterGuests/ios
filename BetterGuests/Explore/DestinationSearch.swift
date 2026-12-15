import Foundation

struct DestinationSuggestion: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let label: String
    let listingCount: Int

    var title: String { label.isEmpty ? name : label }
    var staysLabel: String { "\(listingCount) \(listingCount == 1 ? "stay" : "stays")" }
}

struct ListingSearch: Decodable {
    enum Status: String {
        case ok
        case noListingsInArea = "no_listings_in_area"
        case tooManyGuests = "too_many_guests"
        case unavailableForDates = "unavailable_for_dates"
        case unknownDestination = "unknown_destination"
        case geocoderUnavailable = "geocoder_unavailable"
    }

    struct Place: Decodable {
        let id: String
        let name: String
        let label: String
    }

    struct Counts: Decodable {
        let inArea: Int
        let fitGuests: Int
        let matching: Int
    }

    let status: Status
    let destination: Place?
    let suggestions: [DestinationSuggestion]
    let listings: [Listing]
    let counts: Counts

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let raw = try values.decodeIfPresent(String.self, forKey: .status) ?? ""
        status = Status(rawValue: raw) ?? .ok
        destination = try values.decodeIfPresent(Place.self, forKey: .destination)
        suggestions = try values.decodeIfPresent([DestinationSuggestion].self, forKey: .suggestions) ?? []
        listings = try values.decodeIfPresent([Listing].self, forKey: .listings) ?? []
        counts = try values.decodeIfPresent(Counts.self, forKey: .counts) ?? Counts(inArea: 0, fitGuests: 0, matching: 0)
    }

    private enum CodingKeys: String, CodingKey {
        case status, destination, suggestions, listings, counts
    }
}

struct SearchRequest: Equatable, Sendable {
    var place = ""
    var guests = 0
    var dates = DateSelection()

    var trimmedPlace: String { place.trimmingCharacters(in: .whitespacesAndNewlines) }

    var queryItems: [URLQueryItem] {
        var items: [URLQueryItem] = []
        if !trimmedPlace.isEmpty { items.append(URLQueryItem(name: "q", value: trimmedPlace)) }
        if guests > 0 { items.append(URLQueryItem(name: "guests", value: String(guests))) }
        if let start = dates.start, let end = dates.end, start < end {
            items.append(URLQueryItem(name: "check_in", value: start.iso))
            items.append(URLQueryItem(name: "check_out", value: end.iso))
        }
        return items
    }
}

struct SearchEmptyState: Equatable {
    let title: String
    let message: String

    init(_ search: ListingSearch?, place typed: String, filteredOut: Bool) {
        let place = search?.destination?.name ?? (typed.isEmpty ? "this area" : typed)
        if filteredOut {
            title = "Your filters hide every stay here"
            message = "There are stays in \(place), but none match your filters."
            return
        }
        switch search?.status {
        case .unknownDestination:
            title = "We could not find “\(typed)”"
            message = search?.suggestions.isEmpty == false
                ? "Check the spelling, or pick one of the places below."
                : "Check the spelling, or search a town, state or national park."
        case .geocoderUnavailable:
            title = "Place search is down for a moment"
            message = "We could not look up that place. Try again, or search a town or state."
        case .tooManyGuests:
            let count = search?.counts.inArea ?? 0
            title = "No stay here fits that many guests"
            message = "\(count) \(count == 1 ? "stay is" : "stays are") in \(place), but none sleeps your group."
        case .unavailableForDates:
            title = "Booked on those dates"
            message = "Every stay in \(place) is taken for your dates. Try other dates."
        case .noListingsInArea:
            title = "No stays in \(place) yet"
            message = "Zoom out or search a nearby town."
        case .ok, nil:
            title = "No stays here yet"
            message = "Move the map or search another place."
        }
    }
}

private struct SuggestionList: Decodable { let suggestions: [DestinationSuggestion] }

extension APIClient {
    static let maxSearchLength = 120

    func suggestDestinations(_ text: String) async throws -> [DestinationSuggestion] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, query.utf8.count <= Self.maxSearchLength, !usesFixtures else { return [] }
        do {
            return try await get(
                "api/v1/destinations/suggest",
                query: [URLQueryItem(name: "q", value: query)],
                fixture: "",
                as: SuggestionList.self
            ).suggestions
        } catch APIError.notFound {
            return []
        }
    }

    func searchListings(_ request: SearchRequest) async throws -> ListingSearch? {
        guard !request.trimmedPlace.isEmpty, request.trimmedPlace.utf8.count <= Self.maxSearchLength, !usesFixtures else {
            return nil
        }
        do {
            return try await get("api/v1/listings/search", query: request.queryItems, fixture: "", as: ListingSearch.self)
        } catch APIError.notFound {
            return nil
        }
    }
}
