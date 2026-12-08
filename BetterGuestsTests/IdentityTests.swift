import XCTest
@testable import BetterGuests

@MainActor
final class IdentityTests: XCTestCase {
    private func api(_ reply: StubServer.Reply) -> MemberAPI {
        MemberAPI(client: StubServer.client(reply), session: TokenSession())
    }

    private func session(_ json: String) throws -> IDSession {
        try JSONDecoder.betterGuests.decode(IDSession.self, from: Data(json.utf8))
    }

    func testSessionDecodesTheServerObject() throws {
        let found = try session("""
        {"id":"s1","state":"awaiting_document","document_type":"drivers_license","expires_at":"2026-12-01T10:00:00Z",
        "sides_uploaded":["front","mystery"],"phone_connected":true,"assurance":"none"}
        """)
        XCTAssertEqual(found.id, "s1")
        XCTAssertEqual(found.state, .awaitingDocument)
        XCTAssertEqual(found.documentType, .driversLicense)
        XCTAssertEqual(found.sidesUploaded, [.front])
        XCTAssertTrue(found.phoneConnected)
    }

    func testNotStartedHasNoIDAndAnUnknownStateCountsAsEnded() throws {
        XCTAssertEqual(try session(#"{"state":"not_started"}"#).state, .notStarted)
        XCTAssertEqual(try session(#"{"id":"s","state":"brand_new"}"#).state, .expired)
    }

    func testUploadReadsTheCapitalisedQualityKey() throws {
        let upload = try JSONDecoder.betterGuests.decode(IDUpload.self, from: Data("""
        {"session":{"id":"s1","state":"document_received"},"quality":{"Width":900,"Problems":["glare","blurry"]}}
        """.utf8))
        XCTAssertEqual(upload.quality?.problems, ["glare", "blurry"])
        XCTAssertEqual(IDFlow.tips(for: ["glare", "blurry", "other"], side: .front).count, 2)
    }

    func testSidesFollowTheDocumentAndBarcode() {
        XCTAssertEqual(IDFlow.sides(for: .driversLicense), [.front, .back])
        XCTAssertEqual(IDFlow.sides(for: .driversLicense, frontOnly: true), [.front])
        XCTAssertEqual(IDFlow.sides(for: .passport), [.passport])
        XCTAssertEqual(IDFlow.sides(for: .stateID, selfieRequired: true), [.front, .back, .selfie])
    }

    func testAutoCaptureTakesACardOnceItHoldsStill() {
        let guide = CGRect(x: 0, y: 0, width: 300, height: 190)
        let card = CGRect(x: 10, y: 8, width: 280, height: 175)
        var rules = IDAutoCapture(side: .front)
        let taken = (1...7).map { _ in rules.see(card, guide: guide) }
        XCTAssertEqual(taken, [false, false, false, false, false, false, true])
        XCTAssertEqual(rules.sighting, .searching)
    }

    func testAutoCaptureWaitsWhileTheCardMovesOrIsTooSmall() {
        let guide = CGRect(x: 0, y: 0, width: 300, height: 190)
        var rules = IDAutoCapture(side: .back)
        for step in 0..<20 {
            let shaking = CGRect(x: step % 2 == 0 ? 0 : 30, y: 8, width: 270, height: 170)
            XCTAssertFalse(rules.see(shaking, guide: guide))
        }
        XCTAssertEqual(rules.sighting, .moving)
        let far = CGRect(x: 100, y: 60, width: 100, height: 63)
        for _ in 0..<20 { XCTAssertFalse(rules.see(far, guide: guide)) }
        XCTAssertFalse(rules.see(nil, guide: guide))
        XCTAssertEqual(rules.sighting, .searching)
    }

    func testAutoCaptureAcceptsACardSittingInsideTheFrame() {
        let guide = CGRect(x: 0, y: 0, width: 300, height: 190)
        let card = CGRect(x: 51, y: 32, width: 198, height: 125)
        var rules = IDAutoCapture(side: .front)
        XCTAssertTrue((1...7).map { _ in rules.see(card, guide: guide) }.last == true)
    }

    func testAutoCaptureWobbleCostsOneStepNotAllOfThem() {
        let guide = CGRect(x: 0, y: 0, width: 300, height: 190)
        let card = CGRect(x: 10, y: 8, width: 270, height: 170)
        let nudged = card.offsetBy(dx: 20, dy: 0)
        var rules = IDAutoCapture(side: .front)
        for _ in 1...5 { XCTAssertFalse(rules.see(card, guide: guide)) }
        XCTAssertFalse(rules.see(nudged, guide: guide))
        XCTAssertEqual(rules.sighting, .moving)
        let taken = (1...3).map { _ in rules.see(nudged, guide: guide) }
        XCTAssertEqual(taken, [false, false, true])
    }

    func testAutoCaptureStartsOverWhenTheCardIsLost() {
        let guide = CGRect(x: 0, y: 0, width: 300, height: 190)
        let card = CGRect(x: 10, y: 8, width: 270, height: 170)
        var rules = IDAutoCapture(side: .front)
        for _ in 1...6 { XCTAssertFalse(rules.see(card, guide: guide)) }
        XCTAssertFalse(rules.see(nil, guide: guide))
        let taken = (1...7).map { _ in rules.see(card, guide: guide) }
        XCTAssertEqual(taken, [false, false, false, false, false, false, true])
    }

    func testAutoCaptureAcceptsACardSittingAFairWayInsideTheFrame() {
        let guide = CGRect(x: 0, y: 0, width: 300, height: 190)
        let card = CGRect(x: 40, y: 25, width: 220, height: 140)
        var rules = IDAutoCapture(side: .front)
        let taken = (1...7).map { _ in rules.see(card, guide: guide) }
        XCTAssertEqual(taken.last, true)
    }

    func testAutoCaptureSurvivesATinyWobble() {
        let guide = CGRect(x: 0, y: 0, width: 300, height: 190)
        var rules = IDAutoCapture(side: .front)
        for step in 0..<8 {
            let jitter = CGFloat(step % 2 == 0 ? 0 : 6)
            let card = CGRect(x: 10 + jitter, y: 8, width: 280, height: 175)
            if rules.see(card, guide: guide) { return }
        }
        XCTFail("A card held with a slight wobble should still be taken")
    }

    func testSelfieCountsDownBeforeCapture() {
        let guide = CGRect(x: 0, y: 0, width: 300, height: 400)
        let face = CGRect(x: 75, y: 100, width: 150, height: 190)
        var rules = IDAutoCapture(side: .selfie)
        XCTAssertFalse(rules.see(face, guide: guide))
        XCTAssertFalse(rules.see(face, guide: guide))
        XCTAssertEqual(rules.hint, "Hold still… 3")
        XCTAssertTrue((1...14).map { _ in rules.see(face, guide: guide) }.last == true)
    }

    func testFramingMapsThePictureOntoAFilledStage() {
        let stage = CGSize(width: 300, height: 600)
        let mapped = IDFraming.onStage(
            CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5),
            picture: CGSize(width: 1200, height: 1600),
            stage: stage
        )
        XCTAssertEqual(mapped, CGRect(x: 37.5, y: 150, width: 225, height: 300))
        let guide = IDFraming.guide(in: stage, side: .front)
        XCTAssertEqual(guide.midX, 150, accuracy: 0.001)
        XCTAssertEqual(guide.width / guide.height, 85.6 / 54, accuracy: 0.001)
    }

    func testBarcodeRules() {
        XCTAssertTrue(IDFlow.readsBarcode(issuer: "CA", skip: false))
        XCTAssertFalse(IDFlow.readsBarcode(issuer: "CA", skip: true))
        for state in ["NE", "NH", "OR", "RI", "TX", "VA"] { XCTAssertFalse(IDFlow.readsBarcode(issuer: state, skip: false)) }
        XCTAssertTrue(IDFlow.passportOnly("NH"))
        XCTAssertFalse(IDFlow.passportOnly("TX"))
        XCTAssertEqual(IDFlow.submitQuery(issuer: "CA", skipBarcode: true).map(\.name), ["issuing_region", "barcode"])
        XCTAssertTrue(IDFlow.submitQuery(issuer: "", skipBarcode: false).isEmpty)
    }

    func testReadyToSendNeedsEveryRequiredSide() throws {
        let kind = IDDocumentType.driversLicense
        XCTAssertFalse(IDFlow.readyToSend(IDSession(state: .documentReceived)))
        XCTAssertFalse(IDFlow.readyToSend(IDSession(state: .documentReceived, documentType: kind, sidesUploaded: [.front])))
        XCTAssertTrue(IDFlow.readyToSend(IDSession(state: .documentReceived, documentType: kind, sidesUploaded: [.front, .back])))
        XCTAssertTrue(IDFlow.readyToSend(IDSession(state: .documentReceived, documentType: kind, sidesUploaded: [.front]), frontOnly: true))
    }

    func testStepsAndNavigation() {
        let steps = IDFlow.steps(askIssuer: true, sides: [.front, .back])
        XCTAssertEqual(steps, [.kind, .issuer, .side(.front), .side(.back), .review])
        XCTAssertEqual(IDFlow.nextOpenStep(sides: [.front, .back], uploaded: [.front]), .side(.back))
        XCTAssertEqual(IDFlow.nextOpenStep(sides: [.front, .back], uploaded: [.front, .back]), .review)
        XCTAssertEqual(IDFlow.stepBefore(steps, .issuer), .kind)
        XCTAssertNil(IDFlow.stepBefore(steps, .kind))
    }

    func testOpeningSkipsTheCheckForAVerifiedAccount() {
        let verified = VerificationStanding(status: "completed", verified: true)
        XCTAssertEqual(IDFlow.opening(standing: verified, latest: nil, updating: false), .leave)
        XCTAssertEqual(IDFlow.opening(standing: verified, latest: nil, updating: true), .disclosure)
        let review = VerificationStanding(status: "needs_review", verified: true)
        XCTAssertEqual(IDFlow.opening(standing: review, latest: nil, updating: false), .disclosure)
    }

    func testOpeningShowsAnInReviewCheck() {
        let waiting = IDSession(id: "s", state: .manualReview)
        XCTAssertEqual(IDFlow.opening(standing: nil, latest: waiting, updating: false), .result(waiting))
        XCTAssertEqual(IDFlow.opening(standing: nil, latest: IDSession(state: .rejected), updating: false), .disclosure)
    }

    func testOnlyTheKnownTermsVersionHasDisclosureText() {
        XCTAssertNotNil(IDDisclosure.items(for: IDDisclosure.documentVersion))
        XCTAssertNil(IDDisclosure.items(for: "native-id-2099-01-01"))
        XCTAssertEqual(IDDisclosure.documentVersion, "native-id-2026-11-29")
    }

    func testHandoffTokenComesFromTheFragmentOnly() throws {
        let token = String(repeating: "a", count: 43)
        XCTAssertEqual(IDHandoff.token(from: try XCTUnwrap(URL(string: "https://better-guests.com/verify/continue#t=\(token)"))), token)
        XCTAssertNil(IDHandoff.token(from: try XCTUnwrap(URL(string: "https://better-guests.com/verify/continue?t=\(token)"))))
        XCTAssertNil(IDHandoff.token(from: try XCTUnwrap(URL(string: "https://better-guests.com/verify/continue#t=short"))))
        XCTAssertNil(IDHandoff.token(from: try XCTUnwrap(URL(string: "https://better-guests.com/trips#t=\(token)"))))
    }

    func testStartSendsConsentAndPolicyVersion() async throws {
        let member = api(.init(status: 201, body: #"{"session":{"id":"s1","state":"awaiting_document"},"handoff_token":"tok","handoff_expires_at":"2026-12-01T10:10:00Z"}"#))
        let started = try await member.startIDSession(policyVersion: IDDisclosure.documentVersion)
        let sent = try XCTUnwrap(StubServer.seen.first)
        XCTAssertEqual(started.session.id, "s1")
        XCTAssertEqual(sent.method, "POST")
        XCTAssertEqual(sent.url.path, "/api/v1/identity/sessions")
        XCTAssertEqual(sent.headers["Authorization"], "Bearer test-token")
        let body = try JSONSerialization.jsonObject(with: sent.body) as? [String: Any]
        XCTAssertEqual(body?["consent"] as? Bool, true)
        XCTAssertEqual(body?["policy_version"] as? String, IDDisclosure.documentVersion)
    }

    func testUploadSendsRawBytesWithSideAndDocumentType() async throws {
        let member = api(.init(body: #"{"session":{"id":"s1","state":"document_received","sides_uploaded":["front"]},"quality":{"Problems":[]}}"#))
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xD9])
        let result = try await member.uploadIDPhoto(
            sessionID: "s1", kind: .driversLicense, side: .front, issuer: "AZ", skipBarcode: false, jpeg: jpeg
        )
        let sent = try XCTUnwrap(StubServer.seen.first)
        XCTAssertEqual(result.session.sidesUploaded, [.front])
        XCTAssertEqual(sent.url.path, "/api/v1/identity/sessions/s1/upload")
        let query = URLComponents(url: sent.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertEqual(query.first { $0.name == "side" }?.value, "front")
        XCTAssertEqual(query.first { $0.name == "document_type" }?.value, "drivers_license")
        XCTAssertEqual(query.first { $0.name == "issuing_region" }?.value, "AZ")
        XCTAssertEqual(sent.headers["Content-Type"], "image/jpeg")
        XCTAssertEqual(sent.body, jpeg)
    }

    func testSubmitCarriesTheIssuerAndBarcodeChoice() async throws {
        let member = api(.init(body: #"{"id":"s1","state":"manual_review"}"#))
        let sent = try await member.submitIDSession(id: "s1", issuer: "CA", skipBarcode: true)
        let request = try XCTUnwrap(StubServer.seen.first)
        XCTAssertEqual(sent.state, .manualReview)
        XCTAssertEqual(request.url.path, "/api/v1/identity/sessions/s1/submit")
        XCTAssertEqual(request.url.query, "issuing_region=CA&barcode=skip")
    }

    func testCancelClaimAndEraseUseTheirRoutes() async throws {
        _ = try await api(.init(body: #"{"id":"s1","state":"cancelled"}"#)).cancelIDSession(id: "s1")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/identity/sessions/s1/cancel")
        _ = try await api(.init(body: #"{"id":"s1","state":"awaiting_document"}"#)).claimIDSession(token: "t")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/identity/sessions/claim")
        XCTAssertEqual(StubServer.seen.first?.json, ["token": "t"])
        try await api(.init(body: "{}")).deleteIDData()
        XCTAssertEqual(StubServer.seen.first?.method, "DELETE")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/verification/data")
    }

    func testRequirementsFallBackToDocumentOnlyWhenTheRouteIsMissing() async throws {
        let missing = try await api(.init(status: 404, body: #"{"error":"not found"}"#)).idRequirements()
        XCTAssertEqual(missing, .documentOnly)
        let live = try await api(.init(body: #"{"policy_version":"native-id-2026-11-29"}"#)).idRequirements()
        XCTAssertEqual(live.policyVersion, "native-id-2026-11-29")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/identity/requirements")
    }

    func testStandingReadsVerifiedAndStatus() async throws {
        let standing = try await api(.init(body: #"{"status":"needs_review","verified":true}"#)).verificationStanding()
        XCTAssertEqual(standing, VerificationStanding(status: "needs_review", verified: true))
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/verification/status")
    }

    func testServerRefusalsKeepTheirMessage() async {
        let member = api(.init(status: 422, body: #"{"error":"choose a document type and side"}"#))
        do {
            _ = try await member.uploadIDPhoto(sessionID: "s1", kind: .passport, side: .selfie, issuer: "", skipBarcode: false, jpeg: Data([1]))
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(APIError.reason(for: error), "Choose a document type and side.")
        }
    }
}
