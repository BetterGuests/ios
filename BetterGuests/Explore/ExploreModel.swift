import Foundation
import Observation

@MainActor
@Observable
final class ExploreModel {
    enum State {
        case loading
        case ready([Listing])
        case failed(String)
    }

    private struct Searched {
        let request: SearchRequest
        let result: ListingSearch?
    }

    private(set) var state: State = .loading
    private var searched: Searched?
    var query = LaunchOptions.string("where") ?? ""
    var when = SearchWhen.fromLaunchOptions()
    var party = GuestCounts()
    var filters = StayFilters()

    var guests: Int { party.seated }

    private let client: APIClient

    init(client: APIClient) {
        self.client = client
    }

    var usesFixtures: Bool { client.usesFixtures }

    var listings: [Listing] {
        guard case .ready(let listings) = state else { return [] }
        return listings
    }

    var dates: DateSelection { when.chosenDates }

    var searchRequest: SearchRequest { SearchRequest(place: query, guests: guests, dates: dates) }

    var serverSearch: ListingSearch? {
        guard let searched, searched.request == searchRequest else { return nil }
        return searched.result
    }

    var isWaitingForSearch: Bool {
        !usesFixtures && !searchRequest.trimmedPlace.isEmpty && searched?.request != searchRequest
    }

    var showsResults: Bool { isSearching || filters.activeCount > 0 }

    var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty || guests > 0 || !when.text.isEmpty
    }

    func load() async {
        if case .failed = state { state = .loading }
        do {
            state = .ready(try await client.listings())
        } catch APIError.notConfigured {
            state = .failed("This build has no server address.")
        } catch is CancellationError {
        } catch {
            if case .ready = state { return }
            state = .failed("Check your connection.")
        }
    }

    func listing(id: String) -> Listing? {
        listings.first { $0.id == id } ?? serverSearch?.listings.first { $0.id == id }
    }

    func search() async {
        let request = searchRequest
        guard !usesFixtures, !request.trimmedPlace.isEmpty else {
            searched = nil
            return
        }
        do {
            let result = try await client.searchListings(request)
            searched = Searched(request: request, result: result)
        } catch is CancellationError {
        } catch {
            searched = Searched(request: request, result: nil)
        }
    }

    func suggestDestinations(_ text: String) async -> [DestinationSuggestion] {
        (try? await client.suggestDestinations(text)) ?? []
    }

    func matches(in listings: [Listing]) -> [Listing] {
        if let found = serverSearch { return found.listings.filter { filters.matches($0) } }
        let wanted = query.trimmingCharacters(in: .whitespaces)
        let destination = Destination.named(wanted)
        return listings.filter { listing in
            let fitsPlace = wanted.isEmpty
                || destination?.holds(listing) == true
                || listing.place.localizedStandardContains(wanted)
                || listing.title.localizedStandardContains(wanted)
                || Regions.name(for: listing).localizedCaseInsensitiveCompare(wanted) == .orderedSame
            return fitsPlace && (listing.maxGuests ?? 0) >= guests && filters.matches(listing)
        }
    }

    func clearSearch() {
        query = ""
        when = SearchWhen()
        party = GuestCounts()
        filters = StayFilters()
    }
}
