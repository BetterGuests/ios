import XCTest
@testable import BetterGuests

@MainActor
final class ReportFeedbackNotificationTests: XCTestCase {
    private func api(_ reply: StubServer.Reply) -> MemberAPI {
        MemberAPI(client: StubServer.client(reply), session: TokenSession())
    }

    private func sentBody() throws -> [String: Any] {
        let body = try XCTUnwrap(StubServer.seen.first?.body)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
    }

    func testListingReportNamesOnlyTheListing() async throws {
        let api = api(.init(status: 201, body: #"{"report":{"id":"r1"}}"#))
        let request = ReportRequest(subject: .listing(id: "l1"), reason: .notReal, details: "  Fake photos  ")
        try await api.fileReport(request)
        XCTAssertEqual(StubServer.seen.first?.method, "POST")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/reports")
        let body = try sentBody()
        XCTAssertEqual(body["target"] as? String, "listing")
        XCTAssertEqual(body["reason"] as? String, "not_real")
        XCTAssertEqual(body["details"] as? String, "Fake photos")
        XCTAssertEqual(body["listing_id"] as? String, "l1")
        XCTAssertNil(body["conversation_id"])
        XCTAssertNil(body["booking_id"])
    }

    func testPersonReportUsesTheConversation() throws {
        let request = ReportRequest(subject: .conversation(id: "c1", target: .host), reason: .offPlatformPayment, details: "x")
        let data = try JSONEncoder.betterGuests.encode(request)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(body["target"] as? String, "host")
        XCTAssertEqual(body["conversation_id"] as? String, "c1")
        XCTAssertNil(body["listing_id"])
    }

    func testReasonsMatchTheServer() {
        XCTAssertEqual(ReportTarget.listing.reasons, [.inaccurate, .notReal, .scam, .other])
        XCTAssertTrue(ReportTarget.guest.reasons.contains(.propertyDamage))
        XCTAssertFalse(ReportTarget.host.reasons.contains(.propertyDamage))
    }

    func testFeedbackSendsPlatformAndScreenshotAsBase64() async throws {
        let api = api(.init(status: 201, body: #"{"feedback":{"id":"f1"}}"#))
        let picture = Data([1, 2, 3])
        try await api.sendFeedback(FeedbackRequest(kind: .bug, step: .hostApproval, message: " Broken ", page: "/app", screenshot: picture))
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/feedback")
        let body = try sentBody()
        XCTAssertEqual(body["kind"] as? String, "bug")
        XCTAssertEqual(body["step"] as? String, "host_approval")
        XCTAssertEqual(body["platform"] as? String, "ios")
        XCTAssertEqual(body["message"] as? String, "Broken")
        XCTAssertEqual(body["screenshot"] as? String, picture.base64EncodedString())
    }

    func testMarkAllReadPostsToTheInboxRoute() async throws {
        let api = api(.init(status: 204))
        try await api.markAllNotificationsRead()
        XCTAssertEqual(StubServer.seen.first?.method, "POST")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/notifications/read")
    }

    func testModelCountsUnreadPerRoleAndBannersOnlyNewArrivals() async {
        let first = #"{"unread_count":1,"notifications":[{"id":"n1","booking_id":"b1","role":"guest","kind":"booking_confirmed","title":"Confirmed","body":"","created_at":"2026-12-01T10:00:00Z"}]}"#
        let model = NotificationsModel()
        await model.refresh(api: api(.init(body: first)))
        XCTAssertEqual(model.unread(role: "guest"), 1)
        XCTAssertNil(model.banner, "the first load should not pop a banner")
        let second = #"{"unread_count":2,"notifications":[{"id":"n2","booking_id":"b2","role":"host","kind":"booking_requested","title":"New request","created_at":"2026-12-01T11:00:00Z"},{"id":"n1","booking_id":"b1","role":"guest","kind":"booking_confirmed","title":"Confirmed","created_at":"2026-12-01T10:00:00Z"}]}"#
        await model.refresh(api: api(.init(body: second)))
        XCTAssertEqual(model.banner?.id, "n2")
        XCTAssertEqual(model.unread(role: "host"), 1)
        await model.markAllRead(api: api(.init(status: 204)))
        XCTAssertEqual(model.unreadCount, 0)
        XCTAssertNil(model.banner)
    }
}
