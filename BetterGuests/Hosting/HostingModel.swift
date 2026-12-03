import Foundation
import Observation

struct HostListingList: Decodable {
    let listings: [HostListing]
}

struct HostListing: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    let city: String?
    let status: String

    var isPublished: Bool { status == "published" }
}

@MainActor
@Observable
final class HostingModel {
    private(set) var listings: [HostListing] = []
    private(set) var bookings: [Booking] = []
    private(set) var state: Loadable<Void> = .loading

    var hasListings: Bool { !listings.isEmpty }

    func owns(_ listingID: String) -> Bool { listings.contains { $0.id == listingID } }

    var requests: [Booking] {
        bookings.filter { $0.status == .requested }.sorted { $0.startsOn < $1.startsOn }
    }

    var stays: [Booking] {
        bookings.filter { [.confirmed, .completed].contains($0.status) }
    }

    func apply(_ booking: Booking) {
        bookings = bookings.map { $0.id == booking.id ? booking : $0 }
    }

    func refreshQuietly(api: MemberAPI) async {
        guard let latest = try? await api.hostBookings() else { return }
        bookings = latest
    }

    func load(api: MemberAPI, signedIn: Bool) async {
        guard signedIn else {
            listings = []
            bookings = []
            state = .loading
            return
        }
        do {
            async let places = api.hostListings()
            async let stays = api.hostBookings()
            (listings, bookings) = try await (places, stays)
            state = .ready(())
        } catch is CancellationError {
        } catch {
            state = .failed
        }
    }
}
