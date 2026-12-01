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

struct HostCashback: Decodable {
    struct Task: Decodable, Identifiable {
        let key: String
        let label: String
        let hint: String?
        var status: String
        let note: String?
        let photoUrl: String?
        let submissionId: String?

        var id: String { key }
        var isWaiting: Bool { status == "checking" }
    }

    struct Bundle: Decodable {
        let key: String
        let label: String
        var tasks: [Task]
    }

    let bookingId: String
    let earnedCents: Int
    let expectedCents: Int
    let capCents: Int
    let cleaningFeeCents: Int?
    let settlesAt: String
    let settlementStatus: String?
    let cashbackRefund: String?
    var bundles: [Bundle]

    var moneyBackName: String { (cleaningFeeCents ?? 0) > 0 ? "Cleaning fee" : "Cash back" }
    var isSettled: Bool { settlementStatus == "settled" }

    var isUndelivered: Bool { cashbackRefund == "pending" || cashbackRefund == "failed" }

    var outcome: String {
        guard isSettled else { return "on track" }
        return isUndelivered ? "not yet delivered" : "returned"
    }

    var shownCents: Int { isSettled && !isUndelivered ? earnedCents : expectedCents }

    func marking(taskKey: String, decision: PhotoDecision) -> HostCashback {
        var copy = self
        for bundle in copy.bundles.indices {
            for task in copy.bundles[bundle].tasks.indices where copy.bundles[bundle].tasks[task].key == taskKey {
                copy.bundles[bundle].tasks[task].status = decision == .approve ? "approved" : "rejected"
            }
        }
        return copy
    }

    var isReviewOpen: Bool {
        guard !isSettled, let deadline = Dates.instant(settlesAt) else { return false }
        return deadline > .now
    }

    var waiting: [(bundle: String, task: Task)] {
        bundles.flatMap { bundle in
            bundle.tasks.filter(\.isWaiting).map { (bundle.label, $0) }
        }
    }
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
        bookings.filter { [.pending, .confirmed, .completed].contains($0.status) }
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
