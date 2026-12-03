import Foundation

enum Verdict: Equatable, Sendable {
    case approve, deny
}

struct DeclineRequest: Encodable {
    let reason: String
}

extension MemberAPI {
    func hostRequests() async throws -> [Booking] {
        if client.usesFixtures {
            return try await hostBookings().filter { $0.status == .requested }
        }
        return try await get("api/v1/hosting/booking-requests", fixture: "", as: BookingList.self).bookings
    }

    func booking(id: String) async throws -> Booking {
        if client.usesFixtures {
            guard let match = try await hostBookings().first(where: { $0.id == id }) else { throw APIError.notFound }
            return match
        }
        return try await get("api/v1/bookings/\(id)", fixture: "", as: Booking.self)
    }

    func approve(_ booking: Booking) async throws -> Booking {
        try requireSignIn()
        if isSample { return booking.answered(.approve, reason: nil) }
        return try await client.send(.post, "api/v1/hosting/bookings/\(booking.id)/approve", token: await session.token())
    }

    func decline(_ booking: Booking, reason: String) async throws -> Booking {
        try requireSignIn()
        if isSample { return booking.answered(.deny, reason: reason) }
        return try await client.send(
            .post,
            "api/v1/hosting/bookings/\(booking.id)/decline",
            body: DeclineRequest(reason: reason),
            token: await session.token()
        )
    }

    func answer(_ booking: Booking, _ verdict: Verdict, reason: String) async throws -> Booking {
        switch verdict {
        case .approve: try await approve(booking)
        case .deny: try await decline(booking, reason: RequestAnswer.written(reason))
        }
    }

    func guestReviews(bookingID: String) async throws -> GuestReviews {
        if client.usesFixtures {
            let all = try await get("", fixture: "fixture-guest-reviews", as: [String: GuestReviews].self)
            return all[bookingID] ?? GuestReviews(count: 0, average: 0, reviews: [])
        }
        return try await get("api/v1/hosting/bookings/\(bookingID)/guest-reviews", fixture: "", as: GuestReviews.self)
    }

    func guestReviewSummary(bookingID: String) async throws -> GuestReviewSummary {
        if client.usesFixtures {
            let all = try await get("", fixture: "fixture-guest-review-summaries", as: [String: GuestReviewSummary].self)
            return all[bookingID] ?? GuestReviewSummary(summary: nil, reviewCount: 0, updatedAt: nil)
        }
        return try await get(
            "api/v1/hosting/bookings/\(bookingID)/guest-reviews/summary",
            fixture: "",
            as: GuestReviewSummary.self
        )
    }
}

extension Booking {
    func answered(_ verdict: Verdict, reason: String?) -> Booking {
        var copy = self
        copy.status = verdict == .approve ? .confirmed : .declined
        copy.declineReason = reason
        return copy
    }
}
