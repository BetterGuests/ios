import XCTest
@testable import BetterGuests

final class HostingTests: XCTestCase {
    private func api(_ reply: StubServer.Reply, session: any SessionProvider = TokenSession()) -> MemberAPI {
        MemberAPI(client: StubServer.client(reply), session: session)
    }

    func testApprovePostsToTheHostingRoute() async throws {
        let api = api(.init(body: Sample.bookingJSON(status: "pending", payment: "succeeded")))
        let answered = try await api.answer(try Sample.booking(), .approve, reason: "")
        XCTAssertEqual(answered.status, .pending)
        XCTAssertEqual(StubServer.seen.first?.method, "POST")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/hosting/bookings/b1/approve")
        XCTAssertEqual(StubServer.seen.first?.headers["Authorization"], "Bearer test-token")
        XCTAssertEqual(StubServer.seen.first?.body.isEmpty, true)
    }

    func testDeclineSendsTheTrimmedReason() async throws {
        let api = api(.init(body: Sample.bookingJSON(status: "declined")))
        _ = try await api.answer(try Sample.booking(), .deny, reason: "  Dates are taken \n")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/hosting/bookings/b1/decline")
        XCTAssertEqual(StubServer.seen.first?.json, ["reason": "Dates are taken"])
    }

    func testPhotoRejectionSendsDecisionAndNote() async throws {
        let api = api(.init(body: #"{"submission":{"id":"s1","status":"rejected"}}"#))
        try await api.reviewPhoto(submissionID: "s1", decision: .reject, note: "Counters are still dirty")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/cashback/submissions/s1/review")
        XCTAssertEqual(StubServer.seen.first?.json, ["decision": "reject", "note": "Counters are still dirty"])
    }

    func testOpeningAConversationNamesTheBooking() async {
        let api = api(.init(status: 404))
        _ = try? await api.openConversation(bookingID: "b1")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/conversations")
        XCTAssertEqual(StubServer.seen.first?.json, ["booking_id": "b1"])
    }

    func testSignedOutHostSendsNothing() async throws {
        let api = api(.init(), session: SignedOutSession())
        do {
            _ = try await api.approve(try Sample.booking())
            XCTFail("expected a sign in error")
        } catch {
            XCTAssertEqual(error as? APIError, .signedOut)
        }
        XCTAssertTrue(StubServer.seen.isEmpty)
    }

    func testRequestsAndReviewsUseTheHostingRoutes() async throws {
        var member = api(.init(body: #"{"bookings":[]}"#))
        _ = try await member.hostRequests()
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/hosting/booking-requests")
        member = api(.init(body: #"{"count":0,"average":0,"reviews":null}"#))
        let reviews = try await member.guestReviews(bookingID: "b1")
        XCTAssertEqual(reviews.count, 0)
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/hosting/bookings/b1/guest-reviews")
        member = api(.init(body: #"{"review_count":1}"#))
        let summary = try await member.guestReviewSummary(bookingID: "b1")
        XCTAssertNil(summary.text)
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/hosting/bookings/b1/guest-reviews/summary")
    }

    func testRefusalCopyFollowsTheWebsite() {
        let paused = APIError(APIFailure(status: 409, body: Data(#"{"error":"this listing is not taking bookings right now"}"#.utf8)))
        XCTAssertEqual(
            RequestAnswer.Refusal(guest: "Jordan", error: paused),
            .message("We could not update Jordan’s request. This listing is not taking bookings right now.")
        )
        XCTAssertEqual(
            RequestAnswer.Refusal(guest: "Jordan", error: APIError.offline),
            .message("We could not update Jordan’s request. You seem to be offline. Try again.")
        )
        XCTAssertEqual(
            RequestAnswer.Refusal(guest: "Jordan", error: APIError(APIFailure(status: 502, body: Data(#"{"error":"x"}"#.utf8)))),
            .message("We could not update Jordan’s request. Something broke on our side. Try again.")
        )
    }

    func testOnlyTheVerificationCodeAsksForAnIDCheck() {
        let lapsed = APIError(APIFailure(status: 403, body: Data(#"{"error":"verify","code":"verification_required"}"#.utf8)))
        let banned = APIError(APIFailure(status: 403, body: Data(#"{"error":"suspended","code":"account_banned"}"#.utf8)))
        XCTAssertEqual(RequestAnswer.Refusal(guest: "Jordan", error: lapsed), .needsID)
        XCTAssertNotEqual(RequestAnswer.Refusal(guest: "Jordan", error: banned), .needsID)
    }

    func testSkippedRequestsGoToTheBackInTheOrderSkipped() throws {
        let all = try ["a", "b", "c"].map { try Sample.booking(id: $0) }
        XCTAssertEqual(RequestAnswer.queue(all, skipped: ["b", "a"]).map(\.id), ["c", "b", "a"])
        XCTAssertEqual(RequestAnswer.queue(all, skipped: ["gone"]).map(\.id), ["a", "b", "c"])
    }

    func testSwipeCommitsOnlyPastTheThreshold() {
        XCTAssertNil(Swipe.verdict(offset: 139, width: 420))
        XCTAssertEqual(Swipe.verdict(offset: 140, width: 420), .approve)
        XCTAssertEqual(Swipe.verdict(offset: -105, width: 300), .deny)
        XCTAssertNil(Swipe.verdict(offset: -104, width: 300))
        XCTAssertNil(Swipe.verdict(offset: 500, width: 0))
    }

    func testPhotoErrorsExplainTheReason() {
        let closed = APIError(APIFailure(status: 409, body: Data(#"{"error":"the review window for this stay has closed"}"#.utf8)))
        XCTAssertEqual(PhotoReview.describe(closed), "The review window for this stay has closed.")
        XCTAssertEqual(PhotoReview.describe(APIError.notFound), "We could not find this booking.")
    }

    func testClosedStaysNeverClaimMoneyWasPaidOrHeld() throws {
        for status in ["declined", "cancelled"] {
            XCTAssertEqual(try Sample.booking(status: status).totalLabel, "Total")
        }
        XCTAssertEqual(try Sample.booking().totalLabel, "Total on hold")
        var paid = try Sample.booking(status: "confirmed")
        paid.paymentStatus = "succeeded"
        XCTAssertEqual(paid.totalLabel, "Total paid")
    }

    func testRequestLedeCountsRequests() {
        XCTAssertEqual(RequestAnswer.lede(waiting: 0), "No requests waiting.")
        XCTAssertEqual(RequestAnswer.lede(waiting: 1), "1 request waiting. Guests are not charged until you approve.")
    }
}
