import Foundation

struct BookingRequest: Encodable, Sendable {
    let listingId: String
    let startsOn: String
    let endsOn: String
    let expectedTotalCents: Int?
    var canTakePayment: Bool? = nil
}

extension BookingRequest {
    init(listingId: String, dates: StayDates, quote: Quote?) {
        self.init(
            listingId: listingId,
            startsOn: dates.startsOn,
            endsOn: dates.endsOn,
            expectedTotalCents: quote?.totalCents,
            canTakePayment: quote?.takesPayment == true ? true : nil
        )
    }
}

struct CreatedBooking: Decodable, Equatable, Sendable {
    let id: String
    var checkoutUrl: String? = nil
}

extension APIClient {
    @discardableResult
    func requestBooking(_ request: BookingRequest, token: String?) async throws -> CreatedBooking? {
        if usesFixtures { return nil }
        guard request.canTakePayment == true else {
            try await send(.post, "api/v1/bookings", body: request, token: token)
            return nil
        }
        return try await send(.post, "api/v1/bookings", body: request, token: token, as: CreatedBooking.self)
    }
}
