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

    private(set) var state: State = .loading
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
        listings.first { $0.id == id }
    }

    func matches(in listings: [Listing]) -> [Listing] {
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
