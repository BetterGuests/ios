import XCTest
@testable import BetterGuests

@MainActor
final class ProfileTests: XCTestCase {
    private func api(_ reply: StubServer.Reply) -> MemberAPI {
        MemberAPI(client: StubServer.client(reply), session: TokenSession())
    }

    func testPublicProfileReadsTheUserRoute() async throws {
        let json = #"{"id":"u1","name":"Priya Rao","member_since":"2024-01-01T00:00:00Z","verified":true,"listing_ids":["l1"],"guest_reviews":{"count":0,"average":0,"reviews":[]}}"#
        let api = api(.init(body: json))
        let profile = try await api.publicProfile(id: "u1")
        XCTAssertEqual(profile.name, "Priya Rao")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/users/u1")
        XCTAssertEqual(StubServer.seen.first?.method, "GET")
    }

    func testMissingProfileIsNotFound() async {
        let api = api(.init(status: 404, body: #"{"error":"profile not found"}"#))
        do {
            _ = try await api.publicProfile(id: "nope")
            XCTFail("expected a failure")
        } catch let error as APIError {
            XCTAssertEqual(error, .notFound)
        } catch {
            XCTFail("unexpected \(error)")
        }
    }

    func testReportPostsTheConversationAndReason() async throws {
        let api = api(.init(status: 201, body: #"{"id":"r1","created_at":"2026-12-01T00:00:00Z"}"#))
        try await api.fileReport(ReportRequest(subject: .conversation(id: "c1", target: .host), reason: .scam, details: "x"))
        let seen = try XCTUnwrap(StubServer.seen.first)
        XCTAssertEqual(seen.url.path, "/api/v1/reports")
        XCTAssertEqual(seen.json?["conversation_id"], "c1")
        XCTAssertEqual(seen.json?["reason"], "scam")
        XCTAssertEqual(seen.json?["target"], "host")
    }

    func testBannerRemovalUsesDelete() async throws {
        let api = api(.init(status: 204))
        try await api.removeBanner()
        XCTAssertEqual(StubServer.seen.first?.method, "DELETE")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/profile/banner")
    }

    func testBannerUrlIsNilWhenEmpty() async throws {
        let api = api(.init(body: #"{"url":""}"#))
        let url = try await api.bannerURL()
        XCTAssertNil(url)
    }

    func testCropFrameKeepsTheImageCoveringTheWindow() {
        let frame = CropFrame(image: CGSize(width: 400, height: 200), window: CGSize(width: 100, height: 100))
        XCTAssertEqual(frame.fillScale, 0.5, accuracy: 0.0001)
        let far = frame.clamped(offset: CGSize(width: 900, height: 900), zoom: 1)
        XCTAssertEqual(far.width, 50, accuracy: 0.0001)
        XCTAssertEqual(far.height, 0, accuracy: 0.0001)
    }

    func testVisibleRectIsCenteredWithoutOffset() {
        let frame = CropFrame(image: CGSize(width: 400, height: 200), window: CGSize(width: 100, height: 100))
        let rect = frame.visibleRect(offset: .zero, zoom: 1)
        XCTAssertEqual(rect, CGRect(x: 100, y: 0, width: 200, height: 200))
    }
}
