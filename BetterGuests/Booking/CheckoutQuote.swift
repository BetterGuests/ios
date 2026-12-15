import Foundation

struct CheckoutQuoteRequest: Encodable, Equatable, Sendable {
    let startsOn: String
    let endsOn: String
    let adults: Int
    let children: Int
    let infants: Int
    let pets: Int
    private(set) var reserve: Bool?

    init(dates: StayDates, guests: GuestCounts) {
        startsOn = dates.startsOn
        endsOn = dates.endsOn
        adults = guests.adults
        children = guests.children
        infants = guests.infants
        pets = guests.pets
    }

    var dates: StayDates { StayDates(startsOn: startsOn, endsOn: endsOn) }

    var isReserving: Bool { reserve == true }

    func reserving() -> CheckoutQuoteRequest {
        var request = self
        request.reserve = true
        return request
    }
}

struct CheckoutQuote: Decodable, Equatable, Sendable {
    enum Kind: Decodable, Equatable, Sendable {
        case stay, fee, tax, discount
        case other(String)

        init(from decoder: any Decoder) throws {
            let value = try decoder.singleValueContainer().decode(String.self)
            switch value {
            case "stay": self = .stay
            case "fee": self = .fee
            case "tax": self = .tax
            case "discount": self = .discount
            default: self = .other(value)
            }
        }
    }

    struct Line: Decodable, Equatable, Sendable {
        let kind: Kind
        let label: String
        let amountCents: Int

        var signedCents: Int { kind == .discount ? -abs(amountCents) : amountCents }

        func amount(currency: String) -> String {
            signedCents < 0
                ? "-" + Money.exact(cents: -signedCents, currency: currency)
                : Money.exact(cents: signedCents, currency: currency)
        }
    }

    let quoteId: String
    let bookingUrl: String
    let currency: String
    let lines: [Line]
    let totalCents: Int

    var totalLabel: String { "Total \(currency.uppercased())" }

    var total: String { Money.exact(cents: totalCents, currency: currency) }

    var checkoutURL: URL? { Self.secureURL(bookingUrl) }

    static func secureURL(_ link: String) -> URL? {
        guard let url = URL(string: link),
              url.scheme?.lowercased() == "https",
              let host = url.host(), !host.isEmpty else { return nil }
        return url
    }
}

enum CheckoutQuoteProblem: Error, Equatable, Sendable {
    case taken
    case closed
    case failed(reason: String, canRetry: Bool)

    static let takenMessage = "Those dates were just booked. Pick new dates."

    init(_ error: any Error) {
        let apiError = error as? APIError
        switch apiError?.status {
        case 409: self = .taken
        case 422: self = .closed
        default: self = .failed(reason: APIError.reason(for: error), canRetry: Self.retryHelps(apiError))
        }
    }

    var message: String? {
        switch self {
        case .taken: Self.takenMessage
        case .closed: nil
        case .failed(let reason, _): reason
        }
    }

    var canRetry: Bool {
        if case .failed(_, let canRetry) = self { return canRetry }
        return false
    }

    private static func retryHelps(_ error: APIError?) -> Bool {
        guard let error else { return true }
        if error == .offline { return true }
        guard let status = error.failure?.status else { return false }
        return status >= 500
    }
}

extension APIClient {
    func checkoutQuote(listingID: String, request: CheckoutQuoteRequest, token: String?) async throws -> CheckoutQuote {
        #if DEBUG
        if usesFixtures { return try await sampleCheckoutQuote(listingID: listingID, request: request) }
        #endif
        return try await send(.post, "api/v1/listings/\(listingID)/checkout-quote", body: request, token: token)
    }
}
