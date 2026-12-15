import XCTest
@testable import BetterGuests

final class CheckoutQuoteTests: XCTestCase {
    private let reply = """
    {"quote_id":"40c9b4fe-6594-4020-8593-886cb91ca35f",
    "booking_url":"https://booking.hospitable.com/book/external/abc/40c9b4fe","currency":"USD",
    "lines":[{"kind":"stay","label":"4 nights","amount_cents":80000},
    {"kind":"fee","label":"Cleaning fee","amount_cents":9000},
    {"kind":"discount","label":"Weekly discount","amount_cents":-4000},
    {"kind":"tax","label":"Lodging taxes","amount_cents":10200},
    {"kind":"service","label":"Booking service","amount_cents":500}],
    "total_cents":95200}
    """

    private func decoded(_ json: String) throws -> CheckoutQuote {
        try JSONDecoder.betterGuests.decode(CheckoutQuote.self, from: Data(json.utf8))
    }

    func testSampleReplyDecodesIncludingAnUnknownKind() throws {
        let quote = try decoded(reply)
        XCTAssertEqual(quote.quoteId, "40c9b4fe-6594-4020-8593-886cb91ca35f")
        XCTAssertEqual(quote.currency, "USD")
        XCTAssertEqual(quote.totalCents, 95200)
        XCTAssertEqual(quote.lines.map(\.kind), [.stay, .fee, .discount, .tax, .other("service")])
        XCTAssertEqual(quote.lines.last?.amount(currency: quote.currency), "$5.00")
    }

    func testLinesKeepServerOrderAndDiscountsShowNegative() throws {
        let quote = try decoded(reply)
        XCTAssertEqual(quote.lines.map(\.label), ["4 nights", "Cleaning fee", "Weekly discount", "Lodging taxes", "Booking service"])
        XCTAssertEqual(quote.lines.map { $0.amount(currency: quote.currency) }, ["$800.00", "$90.00", "-$40.00", "$102.00", "$5.00"])
        let positiveDiscount = reply.replacingOccurrences(of: "-4000", with: "4000")
        XCTAssertEqual(try decoded(positiveDiscount).lines[2].signedCents, -4000)
    }

    func testTotalUsesTheCheckoutQuoteTotalAndCurrency() throws {
        let quote = try decoded(reply)
        XCTAssertEqual(quote.totalLabel, "Total USD")
        XCTAssertEqual(quote.total, "$952.00")
        let lowercase = try decoded(reply.replacingOccurrences(of: #""currency":"USD""#, with: #""currency":"usd""#))
        XCTAssertEqual(lowercase.totalLabel, "Total USD")
    }

    func testOnlySecureLinksOpen() throws {
        XCTAssertEqual(try decoded(reply).checkoutURL?.host(), "booking.hospitable.com")
        XCTAssertNotNil(CheckoutQuote.secureURL("HTTPS://booking.hospitable.com/book/x"))
        for link in ["http://booking.hospitable.com/book/x", "javascript:alert(1)", "booking.hospitable.com/book/x", "https://", "", "file:///etc/hosts"] {
            XCTAssertNil(CheckoutQuote.secureURL(link), link)
        }
    }

    func testListingQuoteFlagDefaultsToTheRequestFlow() throws {
        let base = #"{"nights":[],"stay_cents":0,"total_cents":0,"minimum_nights":1,"currency":"USD""#
        let without = try JSONDecoder.betterGuests.decode(Quote.self, from: Data((base + "}").utf8))
        let direct = try JSONDecoder.betterGuests.decode(Quote.self, from: Data((base + #","direct_checkout":true}"#).utf8))
        XCTAssertFalse(without.isDirectCheckout)
        XCTAssertTrue(direct.isDirectCheckout)
    }

    func testRequestPostsDatesAndGuestsWithTheToken() async throws {
        let client = StubServer.client(.init(body: reply))
        let guests = GuestCounts(adults: 2, children: 1, infants: 0, pets: 1)
        let request = CheckoutQuoteRequest(dates: StayDates(startsOn: "2027-01-10", endsOn: "2027-01-14"), guests: guests)
        let quote = try await client.checkoutQuote(listingID: "l1", request: request, token: "abc")
        let sent = try XCTUnwrap(StubServer.seen.first)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: sent.body) as? [String: Any])
        XCTAssertEqual(quote.totalCents, 95200)
        XCTAssertEqual(sent.method, "POST")
        XCTAssertEqual(sent.url.path, "/api/v1/listings/l1/checkout-quote")
        XCTAssertEqual(sent.headers["Authorization"], "Bearer abc")
        XCTAssertEqual(body["starts_on"] as? String, "2027-01-10")
        XCTAssertEqual(body["ends_on"] as? String, "2027-01-14")
        XCTAssertEqual(body["adults"] as? Int, 2)
        XCTAssertEqual(body["children"] as? Int, 1)
        XCTAssertEqual(body["infants"] as? Int, 0)
        XCTAssertEqual(body["pets"] as? Int, 1)
        XCTAssertNil(body["reserve"])
    }

    func testReserveAsksForTheCheckoutLinkOnlyWhenTheGuestTapsReserve() async throws {
        let client = StubServer.client(.init(body: reply))
        let request = CheckoutQuoteRequest(dates: StayDates(startsOn: "2027-01-10", endsOn: "2027-01-14"), guests: GuestCounts(adults: 2))
        _ = try await client.checkoutQuote(listingID: "l1", request: request.reserving(), token: "abc")
        let sent = try XCTUnwrap(StubServer.seen.first)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: sent.body) as? [String: Any])
        XCTAssertEqual(body["reserve"] as? Bool, true)
        XCTAssertEqual(body["starts_on"] as? String, "2027-01-10")
        XCTAssertEqual(body["adults"] as? Int, 2)
        XCTAssertFalse(request.isReserving)
        XCTAssertTrue(request.reserving().isReserving)
        XCTAssertNotEqual(request, request.reserving())
    }

    func testRefusalsShowTheServerReasonAndOfferRetryOnlyWhenItCanWork() async {
        let steps = #"{"code":"steps_required","error":"finish verifying your account before booking: phone, agreement","missing":["phone","agreement"]}"#
        let cases: [(Int, String, CheckoutQuoteProblem)] = [
            (409, #"{"error":"no"}"#, .taken),
            (422, #"{"error":"no"}"#, .closed),
            (400, #"{"error":"this place needs a longer stay"}"#, .failed(reason: "This place needs a longer stay.", canRetry: false)),
            (403, steps, .failed(reason: "Finish verifying your account before booking: phone, agreement.", canRetry: false)),
            (429, #"{"error":"too many price checks, wait a minute"}"#, .failed(reason: "Too many price checks, wait a minute.", canRetry: false)),
            (401, #"{"error":"no"}"#, .failed(reason: "Sign in again, then try once more.", canRetry: false)),
            (500, #"{"error":"boom"}"#, .failed(reason: "Something went wrong. Try again.", canRetry: true)),
            (503, "", .failed(reason: "Something went wrong. Try again.", canRetry: true)),
        ]
        for (status, body, expected) in cases {
            let client = StubServer.client(.init(status: status, body: body))
            let request = CheckoutQuoteRequest(dates: StayDates(startsOn: "2027-01-10", endsOn: "2027-01-14"), guests: GuestCounts(adults: 1))
            do {
                _ = try await client.checkoutQuote(listingID: "l1", request: request, token: "abc")
                XCTFail("expected a refusal for \(status)")
            } catch {
                let problem = CheckoutQuoteProblem(error)
                XCTAssertEqual(problem, expected, "\(status)")
                XCTAssertEqual(problem.canRetry, expected.canRetry, "\(status)")
            }
        }
        XCTAssertEqual(CheckoutQuoteProblem(APIError.offline), .failed(reason: "You are offline. Try again.", canRetry: true))
        XCTAssertNil(CheckoutQuoteProblem.closed.message)
        XCTAssertEqual(CheckoutQuoteProblem.taken.message, CheckoutQuoteProblem.takenMessage)
        XCTAssertFalse(CheckoutQuoteProblem.taken.canRetry)
    }

    func testCheckoutCardAlwaysShowsCents() throws {
        let json = reply
            .replacingOccurrences(of: #""amount_cents":9000"#, with: #""amount_cents":23000"#)
            .replacingOccurrences(of: #""amount_cents":10200"#, with: #""amount_cents":11262"#)
            .replacingOccurrences(of: #""amount_cents":-4000"#, with: #""amount_cents":-1205"#)
            .replacingOccurrences(of: #""total_cents":95200"#, with: #""total_cents":114057"#)
        let quote = try decoded(json)
        XCTAssertEqual(quote.lines.map { $0.amount(currency: quote.currency) }, ["$800.00", "$230.00", "-$12.05", "$112.62", "$5.00"])
        XCTAssertEqual(quote.total, "$1,140.57")
        XCTAssertEqual(Money.format(cents: 23000), "$230")
        XCTAssertEqual(Money.format(cents: 11262), "$112.62")
        XCTAssertEqual(Money.wholeDollars(cents: 11262), "$113")
    }

    func testFirstListingQuoteSettlesTheTitleOnce() throws {
        var flow = ReserveFlow()
        XCTAssertEqual(flow.mode, .deciding)
        flow.settle(with: try listingQuote(direct: true))
        XCTAssertEqual(flow.mode, .reserve)
        flow.settle(with: nil)
        XCTAssertEqual(flow.mode, .reserve)

        var failed = ReserveFlow()
        failed.settle(with: nil)
        XCTAssertEqual(failed.mode, .request)

        var plain = ReserveFlow()
        plain.settle(with: try listingQuote(direct: false))
        XCTAssertEqual(plain.mode, .request)
    }

    func testRefusedCheckoutFallsBackToRequestForGood() throws {
        var flow = ReserveFlow()
        flow.settle(with: try listingQuote(direct: true))
        flow.checkoutClosed(for: stay("2027-01-10", "2027-01-14"))
        flow.fallBackToRequest()
        XCTAssertEqual(flow.mode, .request)
        XCTAssertNil(flow.closedCheckout)
        flow.settle(with: try listingQuote(direct: true))
        XCTAssertEqual(flow.mode, .request)
    }

    func testClosingCheckoutOffersReopenUntilTheStayChanges() {
        let first = stay("2027-01-10", "2027-01-14")
        let moved = stay("2027-01-11", "2027-01-14")
        let morePeople = CheckoutQuoteRequest(dates: first.dates, guests: GuestCounts(adults: 3))
        var flow = ReserveFlow()
        XCTAssertFalse(flow.hasClosedCheckout(for: first))
        flow.checkoutClosed(for: first)
        XCTAssertTrue(flow.hasClosedCheckout(for: first))
        XCTAssertFalse(flow.hasClosedCheckout(for: moved))
        XCTAssertFalse(flow.hasClosedCheckout(for: nil))
        flow.stayChanged(to: first)
        XCTAssertTrue(flow.hasClosedCheckout(for: first))
        flow.stayChanged(to: moved)
        flow.stayChanged(to: first)
        XCTAssertFalse(flow.hasClosedCheckout(for: first))
        flow.checkoutClosed(for: first)
        flow.stayChanged(to: morePeople)
        XCTAssertFalse(flow.hasClosedCheckout(for: first))
    }

    private func stay(_ start: String, _ end: String) -> CheckoutQuoteRequest {
        CheckoutQuoteRequest(dates: StayDates(startsOn: start, endsOn: end), guests: GuestCounts(adults: 2))
    }

    private func listingQuote(direct: Bool) throws -> Quote {
        let json = #"{"nights":[],"stay_cents":0,"total_cents":0,"minimum_nights":1,"currency":"USD","direct_checkout":\#(direct)}"#
        return try JSONDecoder.betterGuests.decode(Quote.self, from: Data(json.utf8))
    }
}
