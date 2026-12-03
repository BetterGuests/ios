import XCTest
@testable import BetterGuests

@MainActor
final class TripTests: XCTestCase {
    private func api(_ reply: StubServer.Reply) -> MemberAPI {
        MemberAPI(client: StubServer.client(reply), session: TokenSession())
    }

    private func decode<Value: Decodable>(_ type: Value.Type, _ json: String) throws -> Value {
        try JSONDecoder.betterGuests.decode(type, from: Data(json.utf8))
    }

    private func stay(phase: String, opens: String = "2026-12-02T18:00:00Z", canCheckIn: Bool = false) throws -> TripStay {
        try decode(TripStay.self, """
        {"booking_id":"b1","phase":"\(phase)","check_in_at":"2026-11-29T22:00:00Z","check_out_at":"2026-12-02T21:00:00Z",
        "arrival_opens_at":"2026-11-28T22:00:00Z","check_out_opens_at":"\(opens)","time_zone":"America/Phoenix",
        "can_check_in":\(canCheckIn),"can_check_out":false}
        """)
    }

    private func guestBooking(_ status: String) throws -> Booking {
        let json = Sample.bookingJSON(status: status)
            .replacingOccurrences(of: "\"role\":\"host\"", with: "\"role\":\"guest\"")
        return try decode(Booking.self, json)
    }

    private func moment(_ iso: String) throws -> Date { try XCTUnwrap(Dates.instant(iso)) }

    private func cancellationJSON(role: String = "guest", extra: String = "") -> String {
        """
        {"booking_id":"b1","role":"\(role)","can_cancel":true,"can_report":false\(extra)}
        """
    }


    func testCheckoutUnlocksAtTheOpeningTime() throws {
        let stay = try stay(phase: "checked_in")
        XCTAssertEqual(CheckoutWindow(stay: stay, isGuest: true, now: try moment("2026-12-02T17:59:00Z")), .notYet)
        XCTAssertEqual(CheckoutWindow(stay: stay, isGuest: true, now: try moment("2026-12-02T18:00:00Z")), .open)
        XCTAssertEqual(CheckoutWindow(stay: stay, isGuest: false), .none)
        XCTAssertEqual(CheckoutWindow(stay: try self.stay(phase: "checked_out"), isGuest: true), .done)
    }

    func testTheCountdownReadsLikeTheWebsite() {
        let now = Date(timeIntervalSince1970: 0)
        XCTAssertEqual(CheckoutWindow.timeUntil(now.addingTimeInterval(59 * 60), now: now), "59m")
        XCTAssertEqual(CheckoutWindow.timeUntil(now.addingTimeInterval(3600 + 3599), now: now), "2h")
        XCTAssertEqual(CheckoutWindow.timeUntil(now.addingTimeInterval(3 * 86_400), now: now), "3 days")
        XCTAssertEqual(CheckoutWindow.timeUntil(now, now: now), "now")
    }

    func testAFinishedStayAsksForAReviewThenShowsIt() throws {
        let booking = try guestBooking("completed")
        let finished = try stay(phase: "completed")
        let open = try decode(BookingReviews.self, #"{"listing_title":"Loft","role":"guest","subject_name":"Jordan","can_review":true}"#)
        XCTAssertEqual(TripCardModel(booking: booking, stay: finished, reviews: open).action, .review)
        let written = try decode(BookingReviews.self, #"{"listing_title":"Loft","role":"guest","subject_name":"Jordan","can_review":false,"mine":{"id":"r","rating":5}}"#)
        let card = TripCardModel(booking: booking, stay: finished, reviews: written)
        XCTAssertEqual(card.action, .seeReviews)
        XCTAssertTrue(card.steps.allSatisfy { $0.state == .done })
        XCTAssertEqual(TripCardModel(booking: booking, stay: finished).action, .rebook)
    }

    func testHostsReadTheirOwnWordsAndCannotWithdraw() throws {
        let booking = try Sample.booking(status: "confirmed")
        let card = TripCardModel(booking: booking, stay: try stay(phase: "checked_in"))
        XCTAssertEqual(card.headline, "Jordan is staying")
        XCTAssertEqual(card.steps.map(\.label).prefix(2), ["Request received", "You approved"])
        XCTAssertFalse(TripCardModel(booking: try Sample.booking(), stay: nil).canWithdraw)
        XCTAssertTrue(TripCardModel(booking: try guestBooking("requested"), stay: nil).canWithdraw)
    }

    func testCheckInIsOfferedBeforeCheckout() throws {
        let card = TripCardModel(
            booking: try guestBooking("confirmed"),
            stay: try stay(phase: "check_in_open", canCheckIn: true),
            now: try moment("2026-12-02T19:00:00Z")
        )
        XCTAssertEqual(card.action, .checkIn)
    }

    func testTripWritesUseTheServerRoutes() async throws {
        var member = api(.init(body: Sample.bookingJSON(status: "cancelled")))
        _ = try await member.cancelRequest(try Sample.booking())
        XCTAssertEqual(StubServer.seen.first?.method, "POST")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/bookings/b1/cancel")

        let terms = try decode(CancellationOptions.self, cancellationJSON())
        member = api(.init(body: cancellationJSON()))
        _ = try await member.cancelStay(bookingID: "b1", terms: terms)
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/bookings/b1/cancellation")
        XCTAssertEqual(StubServer.seen.first?.body.isEmpty, true)

        member = api(.init(body: cancellationJSON()))
        _ = try await member.reportProblem(bookingID: "b1", details: "  No power \n", terms: terms)
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/bookings/b1/report")
        XCTAssertEqual(StubServer.seen.first?.json, ["details": "No power"])

        member = api(.init(status: 404))
        _ = try? await member.leave(bookingID: "b1", phase: "check_in_open")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/bookings/b1/check-in")
    }

    func testAReviewSendsItsScoresByName() async throws {
        let member = api(.init(status: 201))
        var draft = ReviewDraft(isGuest: true)
        draft.rating = 5
        draft.comment = "  Great spot. "
        draft.scores = ["check_in": 4, "value": 0]
        try await member.createReview(draft.submission(bookingID: "b1"))
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/reviews")
        XCTAssertEqual(
            StubServer.seen.first.map { String(decoding: $0.body, as: UTF8.self) },
            #"{"booking_id":"b1","categories":{"check_in":4},"comment":"Great spot.","rating":5}"#
        )
    }

    func testHostsSkipTheDetailRatings() {
        var draft = ReviewDraft(isGuest: false)
        draft.next()
        XCTAssertEqual(draft.step, .words)
        XCTAssertNil(draft.submission(bookingID: "b1").categories)
        XCTAssertFalse(draft.canSend)
    }

    func testTheCancelWarningFollowsTheRole() throws {
        let guest = try decode(CancellationOptions.self, cancellationJSON())
        XCTAssertEqual(guest.warning, "The host is told. Talk to them about anything you already paid.")
        let host = try decode(CancellationOptions.self, cancellationJSON(role: "host"))
        XCTAssertTrue(host.warning.hasPrefix("Your guest is told."))
    }

    func testACancelledStayNamesWhoCancelled() throws {
        let cancelled = try decode(CancellationOptions.self, cancellationJSON(
            extra: #","cancellation":{"cancelled_by":"host"}"#
        ))
        XCTAssertEqual(cancelled.cancelledHeadline, "The host cancelled")
        XCTAssertEqual(cancelled.cancelledSummary, "This stay is cancelled.")
    }

    func testAGuestWaitsOnTheHostAfterRequesting() throws {
        let card = TripCardModel(booking: try guestBooking("requested"), stay: nil)
        XCTAssertEqual(card.action, .none)
        XCTAssertTrue(card.canWithdraw)
        XCTAssertEqual(card.steps.map(\.label).prefix(2), ["Request sent", "Your host approves"])
    }

    func testRequestingABookingPostsDatesAndExpectedTotal() async throws {
        let client = StubServer.client(.init(status: 201))
        let request = BookingRequest(listingId: "l1", startsOn: "2026-12-12", endsOn: "2026-12-15", expectedTotalCents: 30000)
        try await client.requestBooking(request, token: "abc")
        XCTAssertEqual(StubServer.seen.first?.method, "POST")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/bookings")
        XCTAssertEqual(
            StubServer.seen.first.map { String(decoding: $0.body, as: UTF8.self) },
            #"{"ends_on":"2026-12-15","expected_total_cents":30000,"listing_id":"l1","starts_on":"2026-12-12"}"#
        )
    }

    func testCheckoutOpensOnTheRightStep() {
        XCTAssertEqual(CheckoutStep.opening(.notYet), .locked)
        XCTAssertEqual(CheckoutStep.opening(.open), .items)
        XCTAssertEqual(CheckoutStep.opening(.done), .review)
    }

    func testCheckoutOnlyOpensForTheStaysTheWebsiteAllows() throws {
        let written = try decode(BookingReviews.self, #"{"listing_title":"Loft","role":"guest","subject_name":"Jordan","can_review":false}"#)
        XCTAssertFalse(CheckoutModel.allows(try stay(phase: "completed"), reviews: written))
        XCTAssertTrue(CheckoutModel.allows(try stay(phase: "completed"), reviews: nil))
        XCTAssertTrue(CheckoutModel.allows(try stay(phase: "check_in_open"), reviews: nil))
        XCTAssertFalse(CheckoutModel.allows(try stay(phase: "arrival_ready"), reviews: nil))
        var hosted = try stay(phase: "checked_in")
        hosted.role = "host"
        XCTAssertFalse(CheckoutModel.allows(hosted, reviews: nil))
    }

    func testHostChecklistsSplitIntoShortSteps() {
        XCTAssertEqual(CheckoutList.items(""), CheckoutList.defaults)
        XCTAssertEqual(CheckoutList.items("- Strip the beds\n2. Lock up"), ["Strip the beds", "Lock up"])
        XCTAssertEqual(CheckoutList.items("Strip the beds. Lock up."), ["Strip the beds.", "Lock up."])
        XCTAssertEqual(CheckoutList.items(String(repeating: "a", count: 120)).first?.count, 90)
    }
}
