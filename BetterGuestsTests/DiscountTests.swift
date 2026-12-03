import XCTest
@testable import BetterGuests

@MainActor
final class DiscountTests: XCTestCase {
    private static let tiersJSON = """
    {"tiers":[{"tier":"new","label":"New guests","percent":0},{"tier":"good","label":"Good guests","percent":5},
    {"tier":"great","label":"Great guests","percent":10},{"tier":"top","label":"Top guests","percent":15}],"max_percent":20}
    """

    private func api(_ reply: StubServer.Reply, session: any SessionProvider = TokenSession()) -> MemberAPI {
        MemberAPI(client: StubServer.client(reply), session: session)
    }

    private func decode<Value: Decodable>(_ type: Value.Type, _ json: String) throws -> Value {
        try JSONDecoder.betterGuests.decode(type, from: Data(json.utf8))
    }

    private func tiers() throws -> DiscountTiers { try decode(DiscountTiers.self, Self.tiersJSON) }

    private func discountedQuote(tier: String = "great") throws -> Quote {
        try decode(Quote.self, """
        {"nights":[{"date":"2026-12-12","price_cents":10000},{"date":"2026-12-13","price_cents":10000}],
        "stay_cents":18000,"stay_before_discount_cents":20000,"guest_tier":"\(tier)","discount_percent":10,
        "discount_cents":2000,"cleaning_fee_cents":5000,"total_cents":23000,"minimum_nights":1,"currency":"USD"}
        """)
    }

    func testQuoteDecodesDiscountFields() throws {
        let quote = try discountedQuote()
        XCTAssertEqual(quote.stayBeforeDiscountCents, 20000)
        XCTAssertEqual(quote.guestTier, "great")
        XCTAssertEqual(quote.discountPercent, 10)
        XCTAssertEqual(quote.discountCents, 2000)
        XCTAssertEqual(quote.totalCents, 23000)
    }

    func testQuoteLineAndListedStayUseTheBeforeDiscountTotal() throws {
        let quote = try discountedQuote()
        XCTAssertEqual(quote.listedStayCents, 20000)
        XCTAssertEqual(quote.line, "$100 × 2 nights")
    }

    func testQuoteDiscountLineAndAmount() throws {
        let discount = try XCTUnwrap(try discountedQuote().discount)
        XCTAssertEqual(discount.line, "Great guest discount (10%)")
        XCTAssertEqual(discount.amount, "-$20")
    }

    func testQuoteWithoutDiscountFieldsDecodesAndShowsNoLine() throws {
        let quote = try decode(Quote.self, """
        {"nights":[{"date":"2026-12-12","price_cents":10000}],"stay_cents":10000,"cleaning_fee_cents":0,
        "total_cents":10000,"minimum_nights":1,"currency":"USD"}
        """)
        XCTAssertNil(quote.discount)
        XCTAssertEqual(quote.listedStayCents, 10000)
        XCTAssertEqual(quote.line, "$100 × 1 night")
    }

    func testSignedOutQuoteWithZeroPercentShowsNoLine() throws {
        let quote = try decode(Quote.self, """
        {"nights":[{"date":"2026-12-12","price_cents":10000}],"stay_cents":10000,"stay_before_discount_cents":10000,
        "guest_tier":"","discount_percent":0,"discount_cents":0,"cleaning_fee_cents":0,"total_cents":10000,
        "minimum_nights":1,"currency":"USD"}
        """)
        XCTAssertNil(quote.discount)
    }

    func testUnknownTierStillNamesTheDiscount() {
        XCTAssertEqual(GuestDiscount(tier: "", percent: 5, cents: 500)?.line, "Guest discount (5%)")
        XCTAssertEqual(GuestDiscount(tier: nil, percent: 5, cents: 500)?.line, "Guest discount (5%)")
    }

    func testQuoteRequestSendsTheSignedInToken() async throws {
        let client = StubServer.client(.init(body: """
        {"nights":[],"stay_cents":0,"cleaning_fee_cents":0,"total_cents":0,"minimum_nights":1,"currency":"USD"}
        """))
        _ = try await client.quote(
            listingID: "l1",
            dates: StayDates(startsOn: "2026-12-12", endsOn: "2026-12-14"),
            token: "test-token"
        )
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/listings/l1/quote")
        XCTAssertEqual(StubServer.seen.first?.headers["Authorization"], "Bearer test-token")
    }

    func testQuoteRequestWithoutATokenSendsNoAuthorization() async throws {
        let client = StubServer.client(.init(body: """
        {"nights":[],"stay_cents":0,"cleaning_fee_cents":0,"total_cents":0,"minimum_nights":1,"currency":"USD"}
        """))
        _ = try await client.quote(listingID: "l1", dates: StayDates(startsOn: "2026-12-12", endsOn: "2026-12-14"))
        XCTAssertNil(StubServer.seen.first?.headers["Authorization"])
    }

    func testBookingDecodesDiscountAndTierAsOptional() throws {
        let plain = try Sample.booking()
        XCTAssertNil(plain.discount)
        XCTAssertNil(plain.guestTag)
        let json = Sample.bookingJSON(status: "requested").replacingOccurrences(
            of: "\"stay_cents\":30000,",
            with: "\"stay_cents\":27000,\"stay_before_discount_cents\":30000,\"discount_percent\":10,\"discount_cents\":3000,\"guest_tier\":\"great\","
        )
        let booking = try decode(Booking.self, json)
        XCTAssertEqual(booking.listedStayCents, 30000)
        XCTAssertEqual(booking.discount?.line, "Great guest discount (10%)")
        XCTAssertEqual(booking.discount?.amount, "-$30")
        XCTAssertEqual(booking.guestTag, "Great guest · 10% off")
        XCTAssertEqual(booking.stayLine, "$100 × 3 nights")
    }

    func testTierTagWithoutDiscountIsJustTheTier() {
        XCTAssertEqual(GuestTier.tag(tier: "new", discount: nil), "New guest")
        XCTAssertNil(GuestTier.tag(tier: "", discount: nil))
        XCTAssertNil(GuestTier.tag(tier: nil, discount: nil))
    }

    func testTiersDecodeInOrderWithTheMaximum() throws {
        let tiers = try tiers()
        XCTAssertEqual(tiers.tiers.map(\.tier), ["new", "good", "great", "top"])
        XCTAssertEqual(tiers.tiers.map(\.percent), [0, 5, 10, 15])
        XCTAssertEqual(tiers.maxPercent, 20)
        XCTAssertNil(tiers.problem)
    }

    func testStepperBounds() throws {
        var tiers = try tiers()
        XCTAssertFalse(tiers.canLower("new"))
        XCTAssertTrue(tiers.canRaise("new"))
        tiers.set("top", to: 99)
        XCTAssertEqual(tiers.percent("top"), 20)
        XCTAssertFalse(tiers.canRaise("top"))
        tiers.set("top", to: -3)
        XCTAssertEqual(tiers.percent("top"), 0)
    }

    func testFlatAndOutOfOrderPercentsAreNotAProblem() throws {
        var tiers = try tiers()
        for tier in ["new", "good", "great", "top"] { tiers.set(tier, to: 17) }
        XCTAssertEqual(tiers.tiers.map(\.percent), [17, 17, 17, 17])
        XCTAssertNil(tiers.problem)
        for (tier, percent) in [("new", 12), ("good", 3), ("great", 20), ("top", 0)] { tiers.set(tier, to: percent) }
        XCTAssertEqual(tiers.tiers.map(\.percent), [12, 3, 20, 0])
        XCTAssertNil(tiers.problem)
    }

    func testOutOfRangePercentIsAProblem() throws {
        var tiers = try tiers()
        tiers.tiers[3].percent = 25
        XCTAssertEqual(tiers.problem, "Use whole numbers from 0 to 20.")
    }

    func testLoadingReadsTheHostingRoute() async throws {
        let member = api(.init(body: Self.tiersJSON))
        let loaded = try await member.discountTiers()
        XCTAssertEqual(loaded.percent("good"), 5)
        XCTAssertEqual(StubServer.seen.first?.method, "GET")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/hosting/discount-tiers")
        XCTAssertEqual(StubServer.seen.first?.headers["Authorization"], "Bearer test-token")
    }

    func testSavingPutsAllFourTiers() async throws {
        let member = api(.init(body: Self.tiersJSON))
        var tiers = try tiers()
        tiers.set("good", to: 7)
        _ = try await member.saveDiscountTiers(tiers)
        let seen = try XCTUnwrap(StubServer.seen.first)
        XCTAssertEqual(seen.method, "PUT")
        XCTAssertEqual(seen.url.path, "/api/v1/hosting/discount-tiers")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: seen.body) as? [String: [[String: Any]]])
        let sent = try XCTUnwrap(body["tiers"])
        XCTAssertEqual(sent.map { $0["tier"] as? String }, ["new", "good", "great", "top"])
        XCTAssertEqual(sent.map { $0["percent"] as? Int }, [0, 7, 10, 15])
        XCTAssertFalse(sent.contains { $0["label"] != nil })
    }

    func testModelShowsTheServerMessageWhenSaveFails() async throws {
        let member = api(.init(status: 400, body: #"{"error":"percent is not valid"}"#))
        let model = DiscountTiersModel(api: member)
        model.draft = try tiers()
        await model.save()
        XCTAssertEqual(model.problem, "Percent is not valid.")
    }

    func testModelBlocksAnInvalidSaveBeforeSending() async throws {
        let member = api(.init(body: Self.tiersJSON))
        let model = DiscountTiersModel(api: member)
        var tiers = try tiers()
        tiers.tiers[3].percent = 25
        model.draft = tiers
        await model.save()
        XCTAssertNotNil(model.problem)
        XCTAssertTrue(StubServer.seen.isEmpty)
    }

    func testModelLoadsThenTracksChanges() async throws {
        let member = api(.init(body: Self.tiersJSON))
        let model = DiscountTiersModel(api: member)
        await model.load()
        XCTAssertFalse(model.isChanged)
        var draft = try XCTUnwrap(model.draft)
        draft.set("good", to: 6)
        model.draft = draft
        XCTAssertTrue(model.isChanged)
    }

    func testSavedTiersBecomeTheBaseline() async throws {
        let member = api(.init(body: Self.tiersJSON))
        let model = DiscountTiersModel(api: member)
        var draft = try tiers()
        draft.set("good", to: 7)
        model.draft = draft
        await model.save()
        XCTAssertFalse(model.isChanged)
        XCTAssertNil(model.problem)
    }
}
