import XCTest
@testable import BetterGuests

@MainActor
final class GuestPaymentTests: XCTestCase {
    private let stripeLink = "https://checkout.stripe.com/c/pay/cs_test_a1b2#fidkdWxOYHwn"
    private let dates = StayDates(startsOn: "2027-01-10", endsOn: "2027-01-14")

    private func api(_ reply: StubServer.Reply, then later: [StubServer.Reply] = []) -> MemberAPI {
        MemberAPI(client: StubServer.client(reply, then: later), session: TokenSession())
    }

    private func decode<Value: Decodable>(_ type: Value.Type, _ json: String) throws -> Value {
        try JSONDecoder.betterGuests.decode(type, from: Data(json.utf8))
    }

    private func quote(_ extra: String = "") throws -> Quote {
        try decode(Quote.self, #"{"nights":[],"stay_cents":80000,"total_cents":80000,"minimum_nights":1,"currency":"USD"\#(extra)}"#)
    }

    private func json(_ status: String, payment: String? = nil, role: String = "guest") -> String {
        let extra = payment.map { #","payment":"\#($0)","pays_here":true,"host_name":"Sam"}"# } ?? #","host_name":"Sam"}"#
        return String(Sample.bookingJSON(status: status).dropLast())
            .replacingOccurrences(of: "\"role\":\"host\"", with: "\"role\":\"\(role)\"")
            + extra
    }

    private func booking(_ status: String, payment: String? = nil, role: String = "guest") throws -> Booking {
        try decode(Booking.self, json(status, payment: payment, role: role))
    }

    private func stayJSON(canCheckIn: Bool = true, extra: String = "") -> String {
        """
        {"booking_id":"b1","phase":"check_in_open","check_in_at":"2026-11-29T22:00:00Z","check_out_at":"2026-12-02T21:00:00Z",
        "arrival_opens_at":"2026-11-28T22:00:00Z","time_zone":"America/Phoenix",
        "can_check_in":\(canCheckIn),"can_check_out":false\(extra)}
        """
    }

    private func card(_ status: String, payment: String? = nil, role: String = "guest", stay: TripStay? = nil) throws -> TripCardModel {
        TripCardModel(booking: try booking(status, payment: payment, role: role), stay: stay)
    }

    private func sentBody(_ index: Int = 0) throws -> NSDictionary {
        let data = try XCTUnwrap(StubServer.seen.indices.contains(index) ? StubServer.seen[index].body : nil)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? NSDictionary)
    }

    private var sentPaths: [String] { StubServer.seen.map { "\($0.method) \($0.url.path)" } }

    func testAPaidPlaceSaysItCanTakePaymentAndGetsTheCheckoutLink() async throws {
        let client = StubServer.client(.init(status: 201, body: #"{"id":"b1","status":"awaiting_payment","pays_here":true,"checkout_url":"\#(stripeLink)"}"#))
        let request = BookingRequest(listingId: "l1", dates: dates, quote: try quote(#","pays_here":true"#))
        let created = try await client.requestBooking(request, token: "abc")
        XCTAssertEqual(created, CreatedBooking(id: "b1", checkoutUrl: stripeLink))
        XCTAssertEqual(sentPaths, ["POST /api/v1/bookings"])
        XCTAssertEqual(StubServer.seen.first?.headers["Authorization"], "Bearer abc")
        XCTAssertEqual(
            try sentBody(),
            ["listing_id": "l1", "starts_on": "2027-01-10", "ends_on": "2027-01-14", "expected_total_cents": 80000, "can_take_payment": true]
        )
    }

    func testAnUnpaidPlaceSendsWhatItAlwaysSentAndReadsNothingBack() async throws {
        for unpaid in [try quote(), try quote(#","pays_here":false"#)] {
            let client = StubServer.client(.init(status: 201))
            let created = try await client.requestBooking(BookingRequest(listingId: "l1", dates: dates, quote: unpaid), token: "abc")
            XCTAssertNil(created)
            XCTAssertEqual(
                try sentBody(),
                ["listing_id": "l1", "starts_on": "2027-01-10", "ends_on": "2027-01-14", "expected_total_cents": 80000]
            )
        }
        XCTAssertNil(BookingRequest(listingId: "l1", dates: dates, quote: nil).canTakePayment)
    }

    func testOnlyAStripeCheckoutAddressOpens() {
        XCTAssertEqual(StripeCheckout.url(stripeLink)?.host(), "checkout.stripe.com")
        XCTAssertNotNil(StripeCheckout.url("HTTPS://CHECKOUT.STRIPE.COM/c/pay/x"))
        for link in [
            "http://checkout.stripe.com/c/pay/x",
            "https://checkout.stripe.com.example.com/c/pay/x",
            "https://evil-checkout.stripe.com.co/x",
            "https://stripe.com/c/pay/x",
            "https://checkout.stripe.com@example.com/x",
            "https://someone@checkout.stripe.com/x",
            "https://checkout.stripe.com:8443/x",
            "https://booking.hospitable.com/book/x",
            "javascript:alert(1)",
            "checkout.stripe.com/c/pay/x",
            "",
        ] {
            XCTAssertNil(StripeCheckout.url(link), link)
        }
    }

    func testClosingCheckoutWithoutPayingAsksTheServerAndOffersToFinish() async throws {
        let model = PaidRequestModel(bookingID: "b1", api: api(.init(body: json("awaiting_payment", payment: "finish_paying"))))
        XCTAssertTrue(model.open(stripeLink))
        XCTAssertNil(model.card)
        model.page = nil
        await model.check()
        XCTAssertEqual(sentPaths, ["GET /api/v1/bookings/b1"])
        let card = try XCTUnwrap(model.card)
        XCTAssertEqual(card.headline, "Finish paying")
        XCTAssertEqual(card.note, "Your dates are held for 30 minutes. Your card is charged only if Sam accepts.")
        XCTAssertEqual(card.action, .pay)
        XCTAssertTrue(card.canWithdraw)
    }

    func testAfterPayingTheStatusIsWhateverTheServerSays() async throws {
        let model = PaidRequestModel(bookingID: "b1", api: api(.init(body: json("requested", payment: "card_held"))))
        await model.check()
        XCTAssertEqual(model.card?.headline, "Waiting for Sam")
        XCTAssertEqual(model.card?.note, "Sam has 12 hours to answer, or until check-in if sooner. Your card is held, not charged.")
        XCTAssertEqual(model.card?.action, TripAction.none)
    }

    func testAFailedStatusCheckNeverAssumesAnything() async throws {
        let model = PaidRequestModel(
            bookingID: "b1",
            api: api(
                .init(body: json("awaiting_payment", payment: "finish_paying")),
                then: [.init(failure: .notConnectedToInternet), .init(body: json("requested", payment: "card_held"))]
            )
        )
        await model.check()
        await model.check()
        XCTAssertTrue(model.checkFailed)
        XCTAssertNil(model.booking)
        XCTAssertNil(model.card)
        await model.check()
        XCTAssertFalse(model.checkFailed)
        XCTAssertEqual(model.booking?.payment, .cardHeld)
    }

    func testContinuingOpensTheSameStripePageAgain() async throws {
        let model = PaidRequestModel(bookingID: "b1", api: api(.init(body: #"{"checkout_url":"\#(stripeLink)"}"#)))
        await model.pay()
        XCTAssertEqual(sentPaths, ["POST /api/v1/bookings/b1/checkout"])
        XCTAssertEqual(model.page?.url.host(), "checkout.stripe.com")
    }

    func testAClosedCheckoutPageReadsTheStatusAgain() async throws {
        let model = PaidRequestModel(
            bookingID: "b1",
            api: api(
                .init(status: 409, body: #"{"error":"this payment page has closed, so book the stay again","code":"checkout_ended"}"#),
                then: [.init(body: json("cancelled", payment: "not_finished"))]
            )
        )
        await model.pay()
        XCTAssertNil(model.page)
        XCTAssertEqual(sentPaths, ["POST /api/v1/bookings/b1/checkout", "GET /api/v1/bookings/b1"])
        XCTAssertEqual(model.card?.headline, "Payment not finished")
        XCTAssertEqual(model.card?.note, "You were not charged. The dates are open again.")
        XCTAssertEqual(model.card?.action, .rebook)
    }

    func testCancellingAnUnfinishedRequestReleasesTheDates() async throws {
        let model = PaidRequestModel(
            bookingID: "b1",
            api: api(
                .init(body: json("awaiting_payment", payment: "finish_paying")),
                then: [.init(body: json("cancelled", payment: "not_finished"))]
            )
        )
        await model.check()
        await model.withdraw()
        XCTAssertEqual(sentPaths, ["GET /api/v1/bookings/b1", "POST /api/v1/bookings/b1/cancel"])
        XCTAssertEqual(model.booking?.status, .cancelled)
        XCTAssertEqual(model.card?.canWithdraw, false)
    }

    func testTheTripScreenContinuesCheckoutAndRefusesOtherAddresses() async throws {
        let unpaid = try booking("awaiting_payment", payment: "finish_paying")
        let model = TripModel(booking: unpaid, api: api(.init(body: #"{"checkout_url":"\#(stripeLink)"}"#)))
        await model.pay()
        XCTAssertEqual(sentPaths, ["POST /api/v1/bookings/b1/checkout"])
        XCTAssertEqual(model.checkoutPage?.url.host(), "checkout.stripe.com")
        XCTAssertEqual(model.booking.payment, .finishPaying)

        let refused = TripModel(booking: unpaid, api: api(.init(body: #"{"checkout_url":"https://example.com/pay"}"#)))
        await refused.pay()
        XCTAssertNil(refused.checkoutPage)
    }

    func testEveryPaymentStateReadsLikeTheWebsite() throws {
        let charging = try card("confirmed", payment: "charging")
        XCTAssertEqual(charging.headline, "Sam accepted")
        XCTAssertEqual(charging.note, "We are charging your card now.")

        let failed = try card("cancelled", payment: "failed")
        XCTAssertEqual(failed.headline, "Your payment did not go through")
        XCTAssertEqual(failed.note, "You were not charged, and this booking is off.")
        XCTAssertEqual(failed.action, .rebook)

        XCTAssertEqual(try card("confirmed", payment: "paid").note, "Paid.")
        XCTAssertEqual(try card("confirmed", payment: "paid").headline, "You are booked")
        XCTAssertEqual(
            try card("cancelled", payment: "releasing_hold").note,
            "You are not charged. We are releasing the hold on your card."
        )
        XCTAssertEqual(
            try card("cancelled", payment: "hold_released").note,
            "You are not charged. We released the hold. Your bank can take a few days to show it."
        )
        XCTAssertEqual(
            try card("cancelled", payment: "refund_due").note,
            "Your card was charged after the booking ended. You get all of it back."
        )
        XCTAssertEqual(try card("confirmed", payment: "something_new").headline, "You are booked")
    }

    func testAnUnfinishedPaymentIsAnOpenTripOnItsFirstStep() throws {
        let unfinished = try booking("awaiting_payment", payment: "finish_paying")
        XCTAssertEqual(unfinished.status, .awaitingPayment)
        XCTAssertEqual(unfinished.statusLabel, "Finish paying")
        XCTAssertEqual(TripGroups([unfinished], today: "2026-12-01").upcoming, [unfinished])
        let steps = TripCardModel(booking: unfinished, stay: nil).steps
        XCTAssertEqual(steps.map(\.label).prefix(2), ["Finish paying", "Sam approves"])
        XCTAssertEqual(steps.first?.state, .now)
    }

    func testCheckInAndBookedWaitForThePayment() throws {
        let stay = try decode(TripStay.self, stayJSON())
        let charging = try card("confirmed", payment: "charging", stay: stay)
        XCTAssertEqual(charging.action, TripAction.none)
        XCTAssertEqual(charging.headline, "Sam accepted")
        XCTAssertEqual(try booking("confirmed", payment: "charging").statusLabel, "Payment pending")
        XCTAssertEqual(try card("confirmed", payment: "paid", stay: stay).action, .checkIn)
        XCTAssertEqual(try booking("confirmed", payment: "paid").statusLabel, "Confirmed")
        XCTAssertEqual(try booking("confirmed").statusLabel, "Confirmed")
    }

    func testHostsSeeAPendingPaymentAndWhyAStayWasCalledOff() throws {
        let stay = try decode(TripStay.self, stayJSON())
        let pending = try card("confirmed", payment: "charging", role: "host", stay: stay)
        XCTAssertEqual(pending.headline, "Payment pending")
        XCTAssertEqual(pending.note, "We are charging Jordan’s card. We will tell you when it is paid.")
        XCTAssertEqual(try card("cancelled", payment: "failed", role: "host").note, "Jordan’s payment did not go through.")
        XCTAssertEqual(try card("cancelled", role: "host").note, "")
        let terms = try decode(CancellationOptions.self, #"{"role":"guest","can_cancel":false,"can_report":false,"cancellation":{"cancelled_by":"payment_failed"}}"#)
        XCTAssertEqual(terms.cancelledHeadline, "The payment did not go through")
    }

    func testAddressAndDoorCodeShowOnlyWhatTheServerSends() async throws {
        let waiting = TripModel(booking: try booking("confirmed", payment: "charging"), api: api(.init(body: stayJSON(canCheckIn: false))))
        await waiting.loadDetails()
        XCTAssertNil(waiting.stay?.address)
        XCTAssertNil(waiting.stay?.arrival)

        let details = #","address":{"line1":"1 Pine St","city":"Bend"},"arrival":{"entry_code":"4821"}"#
        let paid = TripModel(booking: try booking("confirmed", payment: "paid"), api: api(.init(body: stayJSON(extra: details))))
        await paid.loadDetails()
        XCTAssertEqual(paid.stay?.address?.lines, ["1 Pine St", "Bend"])
        XCTAssertEqual(paid.stay?.arrival?.entryCode, "4821")
    }

    func testPaidStaysDropTheWordsAboutPayingTheHost() async throws {
        let terms = #"{"role":"guest","can_cancel":true,"can_report":false}"#
        let paid = TripModel(booking: try booking("confirmed", payment: "paid"), api: api(.init(body: terms)))
        await paid.loadCancellation()
        XCTAssertEqual(paid.cancelWarning, "The host is told right away.")
        let unpaid = TripModel(booking: try booking("confirmed"), api: api(.init(body: terms)))
        await unpaid.loadCancellation()
        XCTAssertEqual(unpaid.cancelWarning, "The host is told. Talk to them about anything you already paid.")
    }

    func testTheRequestWordingFollowsWhetherThePlaceTakesPayment() throws {
        XCTAssertFalse(try quote().takesPayment)
        XCTAssertTrue(try quote(#","pays_here":true"#).takesPayment)
        XCTAssertEqual(PaidPlace.requestLabel(paysHere: false), "Request")
        XCTAssertEqual(PaidPlace.requestCopy(paysHere: false), ["Your host confirms your request, then you pay the host directly."])
        XCTAssertEqual(PaidPlace.requestLabel(paysHere: true), "Hold my card and request")
        XCTAssertEqual(PaidPlace.requestCopy(paysHere: true).first, "Next, Stripe holds your card. You are charged only if the host accepts.")
        XCTAssertFalse(PaidPlace.requestCopy(paysHere: true).joined().contains("directly"))
    }

    func testHospitableCheckoutStillDecidesReserveOnItsOwn() throws {
        var flow = ReserveFlow()
        flow.settle(with: try quote(#","pays_here":true"#))
        XCTAssertEqual(flow.mode, .request)
        var direct = ReserveFlow()
        direct.settle(with: try quote(#","direct_checkout":true"#))
        XCTAssertEqual(direct.mode, .reserve)
    }

    func testAChangedPriceOrAnUnknownPaidPlaceAsksTheGuestToLookAgain() async throws {
        let refusals = [
            (#"{"error":"Update the app to book this place","code":"app_update_needed"}"#, false, "This place takes payment here. Check the total, then try again."),
            (#"{"error":"the price changed, check the new total","code":"price_changed","total_cents":90000}"#, true, "The price changed. Check the new total."),
            (#"{"error":"the price changed, check the new total","code":"price_changed","total_cents":90000}"#, false, nil),
            (#"{"error":"you already have a trip on these dates","code":"trip_overlap"}"#, true, nil),
        ]
        for (body, paysHere, expected) in refusals {
            let client = StubServer.client(.init(status: 409, body: body))
            do {
                try await client.requestBooking(BookingRequest(listingId: "l1", dates: dates, quote: nil), token: "abc")
                XCTFail("expected a refusal")
            } catch {
                XCTAssertEqual(PaidPlace.staleQuoteMessage(for: error, paysHere: paysHere), expected)
            }
        }
    }
}
