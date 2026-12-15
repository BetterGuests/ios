import XCTest
@testable import BetterGuests

@MainActor
final class TrustTests: XCTestCase {
    private func api(_ reply: StubServer.Reply) -> MemberAPI {
        MemberAPI(client: StubServer.client(reply), session: TokenSession())
    }

    private let statusJSON = #"{"phone_verified":true,"agreement_accepted":false,"current_agreement_version":"guest-agreement-2026-11-30","id_verified":false,"completed_stays":2,"team_requires_id":false}"#

    func testStatusReadsTheTrustRoute() async throws {
        let status = try await api(.init(body: statusJSON)).trustStatus()
        XCTAssertTrue(status.phoneVerified)
        XCTAssertFalse(status.agreementAccepted)
        XCTAssertFalse(status.isComplete)
        XCTAssertEqual(status.currentAgreementVersion, Trust.agreementVersion)
        XCTAssertEqual(status.completedStays, 2)
        XCTAssertEqual(StubServer.seen.first?.method, "GET")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/trust/status")
        XCTAssertEqual(StubServer.seen.first?.headers["Authorization"], "Bearer test-token")
    }

    func testMissingFieldsReadAsNotDone() throws {
        let status = try JSONDecoder.betterGuests.decode(TrustStatus.self, from: Data("{}".utf8))
        XCTAssertFalse(status.phoneVerified)
        XCTAssertFalse(status.agreementAccepted)
        XCTAssertEqual(status.currentAgreementVersion, "")
    }

    func testPhoneSyncPostsWithoutABody() async throws {
        let status = try await api(.init(body: statusJSON)).syncVerifiedPhone()
        XCTAssertTrue(status.phoneVerified)
        let seen = try XCTUnwrap(StubServer.seen.first)
        XCTAssertEqual(seen.method, "POST")
        XCTAssertEqual(seen.url.path, "/api/v1/trust/phone")
        XCTAssertTrue(seen.body.isEmpty)
    }

    func testPhoneSyncWithoutAVerifiedNumberKeepsTheServerCode() async {
        do {
            _ = try await api(.init(status: 409, body: #"{"code":"phone_not_verified","error":"verify a mobile number first"}"#)).syncVerifiedPhone()
            XCTFail("expected a failure")
        } catch let error as APIError {
            XCTAssertEqual(error.code, Trust.phoneNotVerifiedCode)
        } catch {
            XCTFail("unexpected \(error)")
        }
    }

    func testAgreementSendsTheVersionTheServerExpects() async throws {
        _ = try await api(.init(body: statusJSON)).acceptAgreement()
        let seen = try XCTUnwrap(StubServer.seen.first)
        XCTAssertEqual(seen.method, "POST")
        XCTAssertEqual(seen.url.path, "/api/v1/trust/agreement")
        XCTAssertEqual(seen.json, ["version": "guest-agreement-2026-11-30"])
    }

    func testStepsRequiredListsWhatIsMissing() async {
        let client = StubServer.client(.init(status: 403, body: #"{"error":"finish your account first","code":"steps_required","missing":["phone","agreement"]}"#))
        do {
            try await client.requestBooking(BookingRequest(listingId: "l1", startsOn: "2027-01-02", endsOn: "2027-01-04", expectedTotalCents: nil), token: "t")
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(Trust.missingSteps(in: error), ["phone", "agreement"])
        }
    }

    func testOtherRefusalsAreNotSteps() {
        let idOnly = APIError(APIFailure(status: 403, body: Data(#"{"error":"verify your ID","code":"verification_required","missing":["id_check"]}"#.utf8)))
        XCTAssertNil(Trust.missingSteps(in: idOnly))
        let refused = APIError(APIFailure(status: 403, body: Data(#"{"error":"no","code":"booking_refused"}"#.utf8)))
        XCTAssertNil(Trust.missingSteps(in: refused))
        XCTAssertNil(Trust.missingSteps(in: APIError.offline))
    }

    func testBookingBlockPicksTheScreenThatCanClearIt() {
        func block(_ body: String) -> BookingBlock? {
            Trust.bookingBlock(in: APIError(APIFailure(status: 403, body: Data(body.utf8))))
        }
        XCTAssertEqual(block(#"{"error":"e","code":"verification_required","missing":["id_check"]}"#), .idCheck)
        XCTAssertEqual(block(#"{"error":"e","code":"verification_required"}"#), .idCheck)
        XCTAssertEqual(block(#"{"error":"e","code":"steps_required","missing":["id_check"]}"#), .idCheck)
        XCTAssertEqual(block(#"{"error":"e","code":"steps_required","missing":["phone","agreement"]}"#), .basics)
        XCTAssertEqual(block(#"{"error":"e","code":"steps_required","missing":["agreement","id_check"]}"#), .basics)
        XCTAssertNil(block(#"{"error":"e","code":"booking_refused"}"#))
        XCTAssertNil(Trust.bookingBlock(in: APIError.offline))
    }

    func testMobileNumbersBecomeE164LikeTheWebsite() {
        XCTAssertEqual(Trust.e164("618 555 0100"), "+16185550100")
        XCTAssertEqual(Trust.e164("(618) 555-0100"), "+16185550100")
        XCTAssertEqual(Trust.e164("1 618 555 0100"), "+16185550100")
        XCTAssertEqual(Trust.e164("+44 20 7946 0958"), "+442079460958")
        XCTAssertNil(Trust.e164("555 0100"))
        XCTAssertNil(Trust.e164("+12"))
        XCTAssertNil(Trust.e164(""))
    }
}
