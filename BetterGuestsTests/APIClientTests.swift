import XCTest
@testable import BetterGuests

final class APIClientTests: XCTestCase {
    private struct Body: Encodable {
        let bookingId: String
    }

    private struct Answer: Decodable {
        let totalCents: Int
    }

    func testPostSendsTokenAndSnakeCaseBodyAndDecodesTypedResponse() async throws {
        let client = StubServer.client(.init(status: 201, body: #"{"total_cents":4200}"#))
        let answer: Answer = try await client.send(.post, "api/v1/things", body: Body(bookingId: "b1"), token: "abc")
        let sent = try XCTUnwrap(StubServer.seen.first)
        XCTAssertEqual(answer.totalCents, 4200)
        XCTAssertEqual(sent.method, "POST")
        XCTAssertEqual(sent.url.path, "/api/v1/things")
        XCTAssertEqual(sent.headers["Authorization"], "Bearer abc")
        XCTAssertEqual(sent.headers["Content-Type"], "application/json")
        XCTAssertEqual(sent.json, ["booking_id": "b1"])
    }

    func testPutAndDeleteAcceptAnEmptyReply() async throws {
        let client = StubServer.client(.init(status: 204))
        try await client.send(.put, "api/v1/things/1", body: Body(bookingId: "b1"), token: "abc")
        try await client.send(.delete, "api/v1/things/1", token: "abc")
        XCTAssertEqual(StubServer.seen.map(\.method), ["PUT", "DELETE"])
        XCTAssertTrue(StubServer.seen[1].body.isEmpty)
        XCTAssertNil(StubServer.seen[1].headers["Content-Type"])
    }

    func testConflictKeepsTheServerCodeMessageAndExtraFields() async {
        let client = StubServer.client(.init(status: 409, body: #"{"error":"the price changed","code":"price_changed","total_cents":900}"#))
        let error = await failure { try await client.send(.post, "api/v1/bookings", token: "abc") }
        guard case .conflict(let conflict) = error else { return XCTFail("expected a conflict, got \(String(describing: error))") }
        XCTAssertEqual(conflict.code, "price_changed")
        XCTAssertEqual(conflict.message, "the price changed")
        XCTAssertEqual(conflict.details(as: Answer.self)?.totalCents, 900)
    }

    func testRefusalsMapToOneErrorType() async {
        for (status, expected) in [(401, APIError.signedOut), (404, APIError.notFound)] {
            let client = StubServer.client(.init(status: status, body: #"{"error":"no"}"#))
            let error = await failure { try await client.send(.delete, "api/v1/things/1", token: nil) }
            XCTAssertEqual(error, expected)
        }
        let client = StubServer.client(.init(status: 403, body: #"{"error":"verify your ID","code":"verification_required"}"#))
        let error = await failure { try await client.send(.post, "api/v1/things", token: "abc") }
        XCTAssertEqual(error?.status, 403)
        XCTAssertEqual(error?.code, APIError.verificationRequiredCode)
    }

    func testReadsShareTheSameErrorPath() async {
        let client = StubServer.client(.init(status: 400, body: #"{"error":"this place needs a longer stay"}"#))
        let error = await failure { _ = try await client.get("api/v1/quote", fixture: "", as: Answer.self) }
        XCTAssertEqual(error?.status, 400)
        XCTAssertEqual(error?.serverMessage, "this place needs a longer stay")
    }

    func testNoConnectionIsReportedAsOffline() async {
        let client = StubServer.client(.init(failure: .notConnectedToInternet))
        let error = await failure { try await client.send(.post, "api/v1/things", token: "abc") }
        XCTAssertEqual(error, .offline)
    }

    func testCancelledRequestStaysACancellation() async {
        let client = StubServer.client(.init(failure: .cancelled))
        do {
            try await client.send(.post, "api/v1/things", token: "abc")
            XCTFail("expected cancellation")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
    }

    func testUnreadableReplyIsReported() async {
        let client = StubServer.client(.init(body: "<html>"))
        let error = await failure { _ = try await client.get("api/v1/things", fixture: "", as: Answer.self) }
        XCTAssertEqual(error, .unreadableResponse)
    }

    func testBuildWithoutAServerSendsNothing() async {
        let client = APIClient(source: .unconfigured)
        XCTAssertFalse(client.usesFixtures)
        let error = await failure { try await client.send(.post, "api/v1/things", token: "abc") }
        XCTAssertEqual(error, .notConfigured)
    }

    private func failure(_ work: () async throws -> Void) async -> APIError? {
        do {
            try await work()
            return nil
        } catch {
            return error as? APIError
        }
    }
}
