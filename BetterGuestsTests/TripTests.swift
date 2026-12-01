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
        let json = Sample.bookingJSON(status: status, payment: "succeeded")
            .replacingOccurrences(of: "\"role\":\"host\"", with: "\"role\":\"guest\"")
        return try decode(Booking.self, json)
    }

    private func moment(_ iso: String) throws -> Date { try XCTUnwrap(Dates.instant(iso)) }

    private func cancellationJSON(role: String = "guest", extra: String = "") -> String {
        """
        {"booking_id":"b1","role":"\(role)","can_cancel":true,"amount_cents":50000,"cleaning_fee_cents":9000,
        "refund_cents":29500,"currency":"usd","can_report":false\(extra)}
        """
    }

    private func cashback(statuses: [String], cap: Int = 15000) throws -> TripCashback {
        let tasks = statuses.enumerated()
            .map { #"{"key":"t\#($0.offset)","label":"Task","status":"\#($0.element)"}"# }
            .joined(separator: ",")
        return try decode(TripCashback.self, """
        {"verified":true,"can_earn":true,"earned_cents":0,"expected_cents":0,"cap_cents":\(cap),
        "photos_open_at":"2026-12-02T07:00:00Z","photos_close_at":"2026-12-03T18:00:00Z","settles_at":"2026-12-05T18:00:00Z",
        "bundles":[{"key":"kitchen","label":"Kitchen","amount_cents":5000,"tasks":[\(tasks)]}]}
        """)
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
        XCTAssertEqual(StubServer.seen.first.map { String(decoding: $0.body, as: UTF8.self) }, #"{"refund_cents":29500}"#)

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

    func testThePhotoRoutesAskForATicketFirst() async {
        let member = api(.init(status: 409, body: #"{"error":"the photo window is closed"}"#))
        do {
            try await member.submitPhoto(Data([1, 2, 3]), bookingID: "b1", taskKey: "strip_beds")
            XCTFail("expected a refusal")
        } catch {
            XCTAssertEqual(TripPhoto.describe(error), "The photo window is closed.")
        }
        XCTAssertEqual(StubServer.seen.map(\.url.path), ["/api/v1/bookings/b1/cashback/tasks/strip_beds/photo-upload"])
        XCTAssertEqual(
            StubServer.seen.first.flatMap { try? JSONSerialization.jsonObject(with: $0.body) as? [String: AnyHashable] },
            ["content_type": "image/jpeg", "size_bytes": 3]
        )
    }

    func testLargePhotosShrinkToTheLongestEdge() {
        XCTAssertEqual(TripPhoto.fitted(CGSize(width: 5120, height: 3840)), CGSize(width: 2560, height: 1920))
        XCTAssertEqual(TripPhoto.fitted(CGSize(width: 800, height: 600)), CGSize(width: 800, height: 600))
    }

    func testTheRefundPreviewFollowsTheRole() throws {
        let guest = try decode(CancellationOptions.self, cancellationJSON())
        XCTAssertEqual(guest.warning, "You get back $295 of $500.\nThat includes your whole $90 cleaning fee.")
        let host = try decode(CancellationOptions.self, cancellationJSON(role: "host"))
        XCTAssertTrue(host.warning.hasPrefix("Your guest gets back all $295."))
    }

    func testAFailedRefundSaysSo() throws {
        let failed = try decode(CancellationOptions.self, cancellationJSON(
            extra: #","cancellation":{"cancelled_by":"host","refund_cents":29500,"refund_status":"failed"}"#
        ))
        XCTAssertEqual(failed.cancelledHeadline, "The host cancelled")
        XCTAssertEqual(failed.cancelledSummary, "The $295 refund to your card failed. Our team will send it another way.")
    }

    func testCashBackCountsSentPhotosUpToTheCap() throws {
        let trip = try cashback(statuses: ["checking", "approved", "rejected"])
        XCTAssertEqual(trip.onTrackCents, 3333)
        XCTAssertEqual(trip.queue, [])
        XCTAssertEqual(try cashback(statuses: ["checking"], cap: 1200).onTrackCents, 1200)
        XCTAssertEqual(try cashback(statuses: ["todo", "checking"]).queue.map(\.task.key), ["t0"])
        XCTAssertNotNil(try cashback(statuses: ["todo"], cap: 1200).capNote)
    }

    func testHostChecklistsSplitIntoShortSteps() {
        XCTAssertEqual(CheckoutList.items(""), CheckoutList.defaults)
        XCTAssertEqual(CheckoutList.items("- Strip the beds\n2. Lock up"), ["Strip the beds", "Lock up"])
        XCTAssertEqual(CheckoutList.items("Strip the beds. Lock up."), ["Strip the beds.", "Lock up."])
        XCTAssertEqual(CheckoutList.items(String(repeating: "a", count: 120)).first?.count, 90)
    }

    func testCheckoutOpensOnTheRightStep() {
        XCTAssertEqual(CheckoutStep.opening(.notYet, photosSent: 0), .locked)
        XCTAssertEqual(CheckoutStep.opening(.open, photosSent: 0), .items)
        XCTAssertEqual(CheckoutStep.opening(.open, photosSent: 2), .leave)
        XCTAssertEqual(CheckoutStep.opening(.done, photosSent: 2), .review)
    }

    func testOnlyUnreadGuestCashBackIsCelebrated() {
        func item(_ id: String, role: String = "guest", kind: String = "cashback_paid", read: String? = nil) -> TripNotification {
            TripNotification(id: id, bookingId: "b1", role: role, kind: kind, title: "$1,037.50 is on its way", readAt: read)
        }
        let items = [item("read", read: "2026-12-01T00:00:00Z"), item("host", role: "host"), item("due")]
        XCTAssertEqual(CashBackWin.pick(items, shown: [])?.id, "due")
        XCTAssertEqual(CashBackWin.pick(items, shown: [])?.amount, "$1,037.50")
        XCTAssertNil(CashBackWin.pick(items, shown: ["due"]))
    }

    func testCashBackPhotosOpensTheCameraTipsWhilePhotosCanStillEarn() {
        XCTAssertEqual(CheckoutStep.openingForPhotos(toSend: 4, canEarn: true, verified: true), .coach)
    }

    func testCashBackPhotosAsksAnUnverifiedGuestToVerifyFirst() {
        XCTAssertEqual(CheckoutStep.openingForPhotos(toSend: 4, canEarn: false, verified: false), .offer)
    }

    func testCashBackPhotosShowsWhatWasSentWhenNothingIsLeftOrTheWindowIsShut() {
        XCTAssertEqual(CheckoutStep.openingForPhotos(toSend: 0, canEarn: true, verified: true), .sent)
        XCTAssertEqual(CheckoutStep.openingForPhotos(toSend: 4, canEarn: false, verified: true), .sent)
        XCTAssertNil(CheckoutStep.sent.stage)
    }

    func testTheLastPhotoLeadsWhereTheEntryAndWindowSay() {
        XCTAssertEqual(CheckoutStep.afterPhotos(.checkout, window: .done), .leave)
        XCTAssertEqual(CheckoutStep.afterPhotos(.photos, window: .open), .leave)
        XCTAssertEqual(CheckoutStep.afterPhotos(.photos, window: .done), .review)
        XCTAssertEqual(CheckoutStep.afterPhotos(.photos, window: .notYet), .sent)
    }

    func testEachEntryOnlyOpensForTheStaysTheWebsiteAllows() throws {
        let written = try decode(BookingReviews.self, #"{"listing_title":"Loft","role":"guest","subject_name":"Jordan","can_review":false}"#)
        XCTAssertTrue(CheckoutEntry.photos.allows(try stay(phase: "completed"), reviews: written))
        XCTAssertFalse(CheckoutEntry.checkout.allows(try stay(phase: "completed"), reviews: written))
        XCTAssertTrue(CheckoutEntry.checkout.allows(try stay(phase: "completed"), reviews: nil))
        XCTAssertTrue(CheckoutEntry.photos.allows(try stay(phase: "check_in_open"), reviews: nil))
        XCTAssertFalse(CheckoutEntry.photos.allows(try stay(phase: "arrival_ready"), reviews: nil))
        var hosted = try stay(phase: "checked_in")
        hosted.role = "host"
        XCTAssertFalse(CheckoutEntry.photos.allows(hosted, reviews: nil))
    }

    private func checkout(_ entry: CheckoutEntry, booking: String = "b-now", now: String) async throws -> CheckoutModel {
        let member = MemberAPI(client: APIClient(source: .fixtures), session: TokenSession())
        let model = CheckoutModel(bookingID: booking, api: member, entry: entry)
        await model.load(now: try moment(now))
        return model
    }

    func testPhotosEntryQueuesOnlyUnsentPhotosAndEndsOnWhatWasSent() async throws {
        let early = try moment("2026-12-01T12:00:00Z")
        let model = try await checkout(.photos, now: "2026-12-01T12:00:00Z")
        XCTAssertEqual(model.step, .coach)
        XCTAssertEqual(model.queue.map(\.task.key), ["empty_fridge", "wipe_counters", "strip_beds", "towels_in_hamper"])
        model.go(.photos)
        for _ in model.queue { model.skipPhoto(now: early) }
        XCTAssertEqual(model.step, .sent)
    }

    func testNotNowLeavesThePhotosEntryUntilCheckoutOpens() async throws {
        let model = try await checkout(.photos, now: "2026-12-01T12:00:00Z")
        XCTAssertTrue(model.skipPhotos(now: try moment("2026-12-01T12:00:00Z")))
        XCTAssertFalse(model.skipPhotos(now: try moment("2026-12-02T19:00:00Z")))
        XCTAssertEqual(model.step, .leave)
    }

    func testSkippingTheOfferInCheckoutAlwaysMovesOn() async throws {
        let model = try await checkout(.checkout, now: "2026-12-02T19:00:00Z")
        XCTAssertEqual(model.step, .leave)
        XCTAssertFalse(model.skipPhotos(now: try moment("2026-12-01T12:00:00Z")))
        XCTAssertEqual(model.step, .leave)
    }

    func testAFinishedStayOpensPhotosOnWhatWasSent() async throws {
        let model = try await checkout(.photos, booking: "b-past", now: "2026-12-01T12:00:00Z")
        XCTAssertEqual(model.step, .sent)
        let bundles = try XCTUnwrap(model.cashback).bundles
        XCTAssertEqual(bundles.map(\.line), ["Your host did not accept a photo", "0 of 2 sent"])
        XCTAssertEqual(bundles.first?.rejectionNotes, ["Wipe the counters: Crumbs are still on the counter."])
    }

    func testBundleLinesCountSentPhotosUntilAllAreAccepted() throws {
        XCTAssertEqual(try cashback(statuses: ["checking", "todo"]).bundles.first?.line, "1 of 2 sent")
        XCTAssertEqual(try cashback(statuses: ["approved", "approved"]).bundles.first?.line, "Accepted by your host")
    }

    func testThePhotosNoteFollowsTheWindow() throws {
        let trip = try cashback(statuses: ["todo"])
        XCTAssertEqual(trip.photosNote(now: try moment("2026-12-01T00:00:00Z"))?.hasPrefix("Photos open "), true)
        XCTAssertEqual(trip.photosNote(now: try moment("2026-12-02T12:00:00Z"))?.hasPrefix("Send the rest by "), true)
        XCTAssertEqual(trip.photosNote(now: try moment("2026-12-04T00:00:00Z")), "The photo window for this stay has closed.")
        XCTAssertNil(try cashback(statuses: ["checking"]).photosNote(now: try moment("2026-12-02T12:00:00Z")))
    }

    func testEveryChoreOutlineIsDrawnInsideItsFrame() {
        let frame = CGRect(origin: .zero, size: TaskOutlineArt.box)
        let fallback = TaskOutlineArt(taskKey: "unknown").parts.count
        for key in ["run_dishwasher", "empty_fridge", "wipe_counters", "strip_beds", "towels_in_hamper", "take_out_trash", "lights_thermostat"] {
            let parts = TaskOutlineArt(taskKey: key).parts
            XCTAssertGreaterThan(parts.count, fallback, key)
            for part in parts {
                XCTAssertFalse(part.path.isEmpty, key)
                XCTAssertTrue(frame.contains(part.path.boundingRect), "\(key) \(part.path.boundingRect)")
            }
        }
    }

    func testOutlinePathsFollowRelativeAndSmoothCommands() {
        XCTAssertEqual(SVGPath.path("M50 268l-26 96h252l-26-96").boundingRect, CGRect(x: 24, y: 268, width: 252, height: 96))
        XCTAssertEqual(SVGPath.path("M30 80V40h40").boundingRect, CGRect(x: 30, y: 40, width: 40, height: 40))
        XCTAssertEqual(SVGPath.path("M0 0c0 10 10 10 10 0s10-10 10 0").currentPoint, CGPoint(x: 20, y: 0))
    }
}
