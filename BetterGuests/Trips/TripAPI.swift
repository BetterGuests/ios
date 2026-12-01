import Foundation

private struct CancelStayRequest: Encodable {
    let refundCents: Int
}

private struct ProblemRequest: Encodable {
    let details: String
}

private struct PhotoTicketRequest: Encodable {
    let contentType: String
    let sizeBytes: Int
}

private struct PhotoTicket: Decodable {
    let uploadUrl: String
    let photoKey: String
}

private struct PhotoSubmission: Encodable {
    let photoKey: String
}

private struct PendingReviewList: Decodable {
    let pending: [PendingReview]?
}

enum StayMove: String, Sendable {
    case checkIn = "check-in"
    case checkOut = "check-out"
}

enum TripPhoto {
    static let contentType = "image/jpeg"
    static let maximumBytes = 10 << 20
    static let maximumEdge: CGFloat = 2560

    static func fitted(_ size: CGSize) -> CGSize {
        let scale = min(1, maximumEdge / max(size.width, size.height, 1))
        return CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }

    static func describe(_ error: any Error) -> String {
        let fallback = "Something went wrong. Try again."
        guard let error = error as? APIError else { return fallback }
        if error == .offline { return "The upload did not finish. Check your connection and try again." }
        switch error.status {
        case 503: return "Photo upload is not ready yet. Try again later."
        case 401: return "Please sign in to see this."
        case 404: return "We could not find this booking."
        case 403: return "You do not have access to this."
        case let status? where status < 500: return error.serverMessage.map(APIError.sentence) ?? fallback
        default: return fallback
        }
    }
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
            copy.paymentStatus = "canceled"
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
            copy.cancellation = .init(cancelledBy: terms.role, refundCents: terms.refundCents, refundStatus: "pending")
            return copy
        }
        return try await client.send(
            .post,
            "api/v1/bookings/\(bookingID)/cancellation",
            body: CancelStayRequest(refundCents: terms.refundCents),
            token: await session.token()
        )
    }

    func reportProblem(bookingID: String, details: String, terms: CancellationOptions) async throws -> CancellationOptions {
        try requireSignIn()
        if isSample {
            var copy = terms
            copy.canReport = false
            copy.report = .init(details: details, status: "open", refundCents: 0, refundStatus: nil, note: nil)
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

    func cashback(bookingID: String) async throws -> TripCashback? {
        if client.usesFixtures {
            return try await sampleEntry("fixture-cashback", bookingID, as: TripCashback.self)
        }
        return try await get("api/v1/bookings/\(bookingID)/cashback", fixture: "", as: TripCashback.self)
    }

    func submitPhoto(_ jpeg: Data, bookingID: String, taskKey: String) async throws {
        try requireSignIn()
        if isSample { return }
        let path = "api/v1/bookings/\(bookingID)/cashback/tasks/\(taskKey)"
        let ticket: PhotoTicket = try await client.send(
            .post,
            "\(path)/photo-upload",
            body: PhotoTicketRequest(contentType: TripPhoto.contentType, sizeBytes: jpeg.count),
            token: await session.token()
        )
        guard let url = URL(string: ticket.uploadUrl) else { throw APIError.unreadableResponse }
        try await client.upload(jpeg, to: url, contentType: TripPhoto.contentType)
        try await client.send(
            .post,
            "\(path)/photo",
            body: PhotoSubmission(photoKey: ticket.photoKey),
            token: await session.token()
        )
    }

    private func sampleEntry<Value: Decodable>(_ fixture: String, _ key: String, as type: Value.Type) async throws -> Value? {
        try await get("", fixture: fixture, as: [String: Value].self)[key]
    }
}
