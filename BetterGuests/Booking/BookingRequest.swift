import Foundation

struct BookingRequest: Encodable, Sendable {
    let listingId: String
    let startsOn: String
    let endsOn: String
    let expectedTotalCents: Int?
}

extension APIClient {
    func requestBooking(_ request: BookingRequest, token: String?) async throws {
        if usesFixtures { return }
        try await send(.post, "api/v1/bookings", body: request, token: token)
    }
}
