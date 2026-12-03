import Foundation

private struct ProblemRequest: Encodable {
    let details: String
}

private struct PendingReviewList: Decodable {
    let pending: [PendingReview]?
}

enum StayMove: String, Sendable {
    case checkIn = "check-in"
    case checkOut = "check-out"
}

extension MemberAPI {
    func move(_ step: StayMove, bookingID: String) async throws -> TripStay? {
        try requireSignIn()
        if isSample {
            return try await stay(bookingID: bookingID)?.moved(step)
        }
        let stay: TripStay = try await client.send(
            .post, "api/v1/bookings/\(bookingID)/\(step.rawValue)", token: await session.token()
        )
        return stay
    }

    func leave(bookingID: String, phase: String) async throws -> TripStay? {
        if phase == "check_in_open" { _ = try await move(.checkIn, bookingID: bookingID) }
        return try await move(.checkOut, bookingID: bookingID)
    }

    func cancelRequest(_ booking: Booking) async throws -> Booking {
        try requireSignIn()
        if isSample {
            var copy = booking
            copy.status = .cancelled
            return copy
        }
        return try await client.send(.post, "api/v1/bookings/\(booking.id)/cancel", token: await session.token())
    }

    func cancellation(bookingID: String) async throws -> CancellationOptions? {
        if client.usesFixtures {
            return try await sampleEntry("fixture-cancellations", bookingID, as: CancellationOptions.self)
        }
        return try await get("api/v1/bookings/\(bookingID)/cancellation", fixture: "", as: CancellationOptions.self)
    }

    func cancelStay(bookingID: String, terms: CancellationOptions) async throws -> CancellationOptions {
        try requireSignIn()
        if isSample {
            var copy = terms
            copy.canCancel = false
            copy.canReport = false
            copy.cancellation = .init(cancelledBy: terms.role)
            return copy
        }
        return try await client.send(.post, "api/v1/bookings/\(bookingID)/cancellation", token: await session.token())
    }

    func reportProblem(bookingID: String, details: String, terms: CancellationOptions) async throws -> CancellationOptions {
        try requireSignIn()
        if isSample {
            var copy = terms
            copy.canReport = false
            copy.report = .init(details: details, status: "open", note: nil)
            return copy
        }
        return try await client.send(
            .post,
            "api/v1/bookings/\(bookingID)/report",
            body: ProblemRequest(details: details.trimmingCharacters(in: .whitespacesAndNewlines)),
            token: await session.token()
        )
    }

    func bookingReviews(bookingID: String) async throws -> BookingReviews? {
        if client.usesFixtures {
            return try await sampleEntry("fixture-booking-reviews", bookingID, as: BookingReviews.self)
        }
        return try await get("api/v1/bookings/\(bookingID)/reviews", fixture: "", as: BookingReviews.self)
    }

    func pendingReviews() async throws -> [PendingReview] {
        try await get("api/v1/reviews/pending", fixture: "fixture-pending-reviews", as: PendingReviewList.self).pending ?? []
    }

    func createReview(_ review: ReviewSubmission) async throws {
        try requireSignIn()
        if isSample { return }
        try await client.send(.post, "api/v1/reviews", body: try review.body(), token: await session.token())
    }

    private func sampleEntry<Value: Decodable>(_ fixture: String, _ key: String, as type: Value.Type) async throws -> Value? {
        try await get("", fixture: fixture, as: [String: Value].self)[key]
    }
}
