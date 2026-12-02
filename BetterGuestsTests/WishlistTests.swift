import XCTest
@testable import BetterGuests

private final class FakeWishlistService: WishlistService, @unchecked Sendable {
    var stored: [Wishlist] = []
    var sent: [WishlistChange] = []
    var failure: (any Error)?

    func wishlists() async throws -> [Wishlist] {
        if let failure { throw failure }
        return stored
    }

    func send(_ change: WishlistChange) async throws {
        if let failure { throw failure }
        sent.append(change)
    }
}

private final class Reports {
    var messages: [String] = []
}

@MainActor
final class WishlistStoreTests: XCTestCase {
    private let moment = Date(timeIntervalSince1970: 1_790_000_000)

    private func stay(_ id: String, at time: String? = "2026-11-20T15:00:00Z") -> SavedStay {
        SavedStay(listingId: id, savedAt: time)
    }

    private func list(_ id: String, _ name: String, stays: [String] = []) -> Wishlist {
        Wishlist(id: id, name: name, createdAt: "2026-11-20T15:00:00Z", stays: stays.map { stay($0) })
    }

    private func listing(_ id: String) throws -> Listing {
        let json = #"{"id":"\#(id)","title":"Quiet Loft","location":{"city":"Austin"}}"#
        return try JSONDecoder.betterGuests.decode(Listing.self, from: Data(json.utf8))
    }

    private func loadedStore(
        _ lists: [Wishlist],
        service: FakeWishlistService = FakeWishlistService(),
        reports: Reports = Reports()
    ) async -> (WishlistStore, FakeWishlistService, Reports) {
        service.stored = lists
        var counter = 0
        let store = WishlistStore(
            now: { self.moment },
            makeID: {
                counter += 1
                return "new-\(counter)"
            },
            report: { reports.messages.append($0) }
        )
        store.attach(service)
        _ = await store.ready()
        return (store, service, reports)
    }

    func testListsLoadFromTheAccount() async {
        let (store, _, _) = await loadedStore([list("a", "Beach", stays: ["l1"])])
        XCTAssertEqual(store.phase, .ready)
        XCTAssertEqual(store.lists.map(\.name), ["Beach"])
        XCTAssertTrue(store.isSaved("l1"))
        XCTAssertFalse(store.isSaved("l2"))
    }

    func testALoadFailureLeavesTheStoreFailedAndRetrying() async {
        let service = FakeWishlistService()
        service.failure = APIError.offline
        let (store, _, _) = await loadedStore([], service: service)
        XCTAssertEqual(store.phase, .failed)
        service.failure = nil
        service.stored = [list("a", "Beach")]
        let isReady = await store.ready()
        XCTAssertTrue(isReady)
        XCTAssertEqual(store.lists.count, 1)
    }

    func testAddingAStayShowsAtOnceAndReachesTheServer() async {
        let (store, service, _) = await loadedStore([list("a", "Beach")])
        XCTAssertTrue(store.add("l1", to: "a"))
        XCTAssertTrue(store.isIn("a", "l1"))
        await store.settled()
        XCTAssertEqual(service.sent.count, 1)
        guard case .add(let listID, let saved) = service.sent[0] else { return XCTFail("expected an add") }
        XCTAssertEqual(listID, "a")
        XCTAssertEqual(saved.listingId, "l1")
        XCTAssertNotNil(saved.savedAt)
        XCTAssertTrue(store.isIn("a", "l1"))
    }

    func testAddingTheSameStayTwiceSendsOnce() async {
        let (store, service, _) = await loadedStore([list("a", "Beach")])
        store.add("l1", to: "a")
        store.add("l1", to: "a")
        await store.settled()
        XCTAssertEqual(service.sent.count, 1)
        XCTAssertEqual(store.list("a")?.stays.count, 1)
    }

    func testRemovingAStayThenUndoPutsItBackInPlace() async {
        let (store, service, _) = await loadedStore([list("a", "Beach", stays: ["l1", "l2", "l3"])])
        let undo = store.remove("l2", from: "a")
        XCTAssertEqual(store.list("a")?.listingIds, ["l1", "l3"])
        await store.settled()
        undo()
        XCTAssertEqual(store.list("a")?.listingIds, ["l1", "l2", "l3"])
        await store.settled()
        XCTAssertEqual(service.sent.count, 2)
        guard case .restoreStay(_, let saved, let index) = service.sent[1] else { return XCTFail("expected a restore") }
        XCTAssertEqual(saved.listingId, "l2")
        XCTAssertEqual(saved.savedAt, "2026-11-20T15:00:00Z")
        XCTAssertEqual(index, 1)
    }

    func testRemovingEverywhereThenUndoRestoresEveryList() async {
        let (store, _, _) = await loadedStore([
            list("a", "Beach", stays: ["l1", "l2"]),
            list("b", "Cabins", stays: ["l2", "l3"]),
        ])
        let undo = store.removeEverywhere("l2")
        XCTAssertFalse(store.isSaved("l2"))
        await store.settled()
        undo()
        XCTAssertEqual(store.list("a")?.listingIds, ["l1", "l2"])
        XCTAssertEqual(store.list("b")?.listingIds, ["l2", "l3"])
    }

    func testAFailedAddRollsBackAndShowsTheServerReason() async throws {
        let (store, service, reports) = await loadedStore([list("a", "Beach")])
        let refusal = Data(#"{"error":"nope","code":"listing_not_found"}"#.utf8)
        service.failure = APIError.failed(APIFailure(status: 404, body: refusal))
        store.add("l1", to: "a")
        XCTAssertTrue(store.isIn("a", "l1"))
        await store.settled()
        XCTAssertFalse(store.isIn("a", "l1"))
        XCTAssertEqual(reports.messages, [WishlistCopy.stayGone])
    }

    func testAFailedCreateRemovesTheListAgain() async {
        let (store, service, reports) = await loadedStore([])
        service.failure = APIError.offline
        _ = store.createList(named: "Beach")
        XCTAssertEqual(store.lists.count, 1)
        await store.settled()
        XCTAssertTrue(store.lists.isEmpty)
        XCTAssertEqual(reports.messages, ["You are offline. Try again."])
    }

    func testAFailedDeleteBringsTheListBackWhereItWas() async {
        let (store, service, _) = await loadedStore([list("a", "One"), list("b", "Two"), list("c", "Three")])
        service.failure = APIError.offline
        _ = store.delete("b")
        XCTAssertEqual(store.lists.map(\.id), ["a", "c"])
        await store.settled()
        XCTAssertEqual(store.lists.map(\.id), ["a", "b", "c"])
    }

    func testAFailedRenameKeepsTheOldName() async {
        let (store, service, _) = await loadedStore([list("a", "Beach")])
        service.failure = APIError.offline
        store.rename("a", to: "Lake")
        XCTAssertEqual(store.list("a")?.name, "Lake")
        await store.settled()
        XCTAssertEqual(store.list("a")?.name, "Beach")
    }

    func testTheListLimitStopsANewListWithoutCallingTheServer() async {
        let full = (0..<WishlistRules.listsMax).map { list("id-\($0)", "List \($0)") }
        let (store, service, reports) = await loadedStore(full)
        XCTAssertNil(store.createList(named: "One too many"))
        await store.settled()
        XCTAssertTrue(service.sent.isEmpty)
        XCTAssertEqual(store.lists.count, WishlistRules.listsMax)
        XCTAssertEqual(reports.messages, [WishlistCopy.listLimit])
    }

    func testTheStayLimitStopsAnAddWithoutCallingTheServer() async {
        let ids = (0..<WishlistRules.staysMax).map { "stay-\($0)" }
        let (store, service, reports) = await loadedStore([list("a", "Big", stays: ids)])
        XCTAssertFalse(store.add("one-more", to: "a"))
        await store.settled()
        XCTAssertTrue(service.sent.isEmpty)
        XCTAssertEqual(reports.messages, [WishlistCopy.listFull])
    }

    func testAddingToADeletedListReportsItGone() async {
        let (store, _, reports) = await loadedStore([])
        XCTAssertFalse(store.add("l1", to: "missing"))
        XCTAssertEqual(reports.messages, [WishlistCopy.listGone])
    }

    func testNamesAreCleanedAndCapped() {
        XCTAssertEqual(WishlistRules.cleanName("  Beach \n  trips\t"), "Beach trips")
        XCTAssertEqual(WishlistRules.cleanName("   "), "")
        XCTAssertEqual(WishlistRules.cleanName(String(repeating: "a", count: 80)).count, WishlistRules.nameMax)
        XCTAssertEqual(WishlistRules.cleanName("Hi\u{0007}there"), "Hithere")
    }

    func testANewListGoesFirstWithAClientIDAndTimestamp() async {
        let (store, service, _) = await loadedStore([list("a", "Beach")])
        let created = store.createList(named: "  Lake  ")
        XCTAssertEqual(created?.id, "new-1")
        XCTAssertEqual(created?.name, "Lake")
        XCTAssertEqual(store.lists.map(\.name), ["Lake", "Beach"])
        await store.settled()
        guard case .create(let sent) = service.sent[0] else { return XCTFail("expected a create") }
        XCTAssertEqual(sent.id, "new-1")
        XCTAssertNotNil(sent.createdAt)
    }

    func testAnEmptyNameCreatesNothing() async {
        let (store, service, _) = await loadedStore([])
        XCTAssertNil(store.createList(named: "   "))
        await store.settled()
        XCTAssertTrue(service.sent.isEmpty)
    }

    func testCreatingFromTheSheetSavesTheStayAndAnnouncesIt() async throws {
        let (store, service, _) = await loadedStore([])
        let saved = store.createAndSave(named: "Lake", for: try listing("l1"), viewWishlists: {})
        XCTAssertTrue(saved)
        XCTAssertEqual(store.lists.first?.listingIds, ["l1"])
        XCTAssertEqual(store.notice?.message, "Saved to Lake")
        XCTAssertEqual(store.notice?.action?.label, "View wishlist")
        await store.settled()
        XCTAssertEqual(service.sent.count, 2)
    }

    func testChoosingAListThatHasTheStayRemovesItWithAnUndo() async throws {
        let (store, _, _) = await loadedStore([list("a", "Beach", stays: ["l1"])])
        let closes = store.choose(store.lists[0], for: try listing("l1"), viewWishlists: {})
        XCTAssertFalse(closes)
        XCTAssertFalse(store.isIn("a", "l1"))
        XCTAssertEqual(store.notice?.message, "Removed from Beach")
        store.notice?.action?.run()
        XCTAssertTrue(store.isIn("a", "l1"))
    }

    func testChoosingAListSavesTheStayAndClosesTheSheet() async throws {
        let (store, _, _) = await loadedStore([list("a", "Beach")])
        let closes = store.choose(store.lists[0], for: try listing("l1"), viewWishlists: {})
        XCTAssertTrue(closes)
        XCTAssertTrue(store.isIn("a", "l1"))
        XCTAssertEqual(store.notice?.message, "Saved to Beach")
    }

    func testTappingASavedStayRemovesItEverywhereWithAnUndo() async throws {
        let (store, _, _) = await loadedStore([list("a", "Beach", stays: ["l1"])])
        store.toggleSave(try listing("l1"), signedIn: true, askSignIn: {})
        await Task.yield()
        for _ in 0..<5 where store.isSaved("l1") { await Task.yield() }
        XCTAssertFalse(store.isSaved("l1"))
        XCTAssertEqual(store.notice?.message, "Removed from your wishlists")
    }

    func testTappingAnUnsavedStayOpensTheSheet() async throws {
        let (store, _, _) = await loadedStore([list("a", "Beach")])
        store.toggleSave(try listing("l1"), signedIn: true, askSignIn: {})
        for _ in 0..<5 where store.saving == nil { await Task.yield() }
        XCTAssertEqual(store.saving?.id, "l1")
    }

    func testTappingWhileSignedOutAsksToSignIn() async throws {
        let (store, _, _) = await loadedStore([])
        var asked = false
        store.toggleSave(try listing("l1"), signedIn: false) { asked = true }
        XCTAssertTrue(asked)
        XCTAssertNil(store.saving)
    }

    func testChangesReachTheServerInTheOrderTheyWereMade() async {
        let (store, service, _) = await loadedStore([list("a", "Beach")])
        store.add("l1", to: "a")
        store.add("l2", to: "a")
        _ = store.remove("l1", from: "a")
        store.rename("a", to: "Lake")
        await store.settled()
        XCTAssertEqual(service.sent.count, 4)
        XCTAssertEqual(service.sent.last, .rename(id: "a", name: "Lake"))
    }

    func testSigningOutClearsTheListsAndIgnoresLateReplies() async {
        let (store, service, _) = await loadedStore([list("a", "Beach")])
        store.add("l1", to: "a")
        store.attach(nil)
        await store.settled()
        XCTAssertEqual(store.phase, .signedOut)
        XCTAssertTrue(store.lists.isEmpty)
        XCTAssertTrue(service.sent.isEmpty)
    }

    func testNoticesClearOnDismissal() async throws {
        let (store, _, _) = await loadedStore([])
        store.show(WishlistNotice(message: "Hello"))
        XCTAssertNotNil(store.notice)
        store.dismissNotice()
        XCTAssertNil(store.notice)
    }

    func testCoversUseOnePhotoUnderFourAndAFourPhotoCollageFromFour() {
        let urls = Dictionary(uniqueKeysWithValues: (1...5).map { ("l\($0)", URL(string: "https://x.test/\($0).jpg")!) })
        let few = list("a", "Few", stays: ["l1", "missing", "l2"])
        XCTAssertEqual(WishlistCover.photos(of: few) { urls[$0] }.count, 1)
        let many = list("b", "Many", stays: ["l1", "l2", "l3", "l4", "l5"])
        XCTAssertEqual(WishlistCover.photos(of: many) { urls[$0] }.count, 4)
        XCTAssertTrue(WishlistCover.photos(of: list("c", "None")) { urls[$0] }.isEmpty)
    }

    func testTheServerReplyReadsStaysAndTreatsMissingFieldsAsAvailable() throws {
        let body = #"""
        {"wishlists":[{"id":"a","name":"Beach","created_at":"2026-11-20T15:00:00Z",
        "stays":[{"listing_id":"l1","saved_at":"2026-11-20T15:01:00Z","available":false},{"listing_id":"l2"}]},
        {"id":"b","name":"Empty","stays":null}]}
        """#
        let decoded = try JSONDecoder.betterGuests.decode(WishlistList.self, from: Data(body.utf8)).wishlists
        XCTAssertEqual(decoded[0].stays.map(\.available), [false, true])
        XCTAssertEqual(decoded[0].stays[0].savedAt, "2026-11-20T15:01:00Z")
        XCTAssertTrue(decoded[1].stays.isEmpty)
    }

    func testRefusalCodesBecomeShortSentences() {
        func refusal(_ code: String) -> any Error {
            APIError.failed(APIFailure(status: 409, body: Data(#"{"error":"raw","code":"\#(code)"}"#.utf8)))
        }
        XCTAssertEqual(WishlistCopy.reason(for: refusal("wishlist_limit")), WishlistCopy.listLimit)
        XCTAssertEqual(WishlistCopy.reason(for: refusal("wishlist_full")), WishlistCopy.listFull)
        XCTAssertEqual(WishlistCopy.reason(for: refusal("wishlist_not_found")), WishlistCopy.listGone)
        XCTAssertEqual(WishlistCopy.reason(for: refusal("listing_not_found")), WishlistCopy.stayGone)
        XCTAssertEqual(WishlistCopy.reason(for: APIError.offline), "You are offline. Try again.")
    }
}

@MainActor
final class WishlistAPITests: XCTestCase {
    private func api(_ reply: StubServer.Reply = .init(status: 204)) -> MemberAPI {
        MemberAPI(client: StubServer.client(reply), session: TokenSession())
    }

    private func body() throws -> [String: Any] {
        let data = try XCTUnwrap(StubServer.seen.first?.body)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testListingReadsTheAccountWithTheBearerToken() async throws {
        let api = api(.init(body: #"{"wishlists":[{"id":"a","name":"Beach","stays":[]}]}"#))
        let lists = try await api.wishlists()
        XCTAssertEqual(lists.map(\.name), ["Beach"])
        let seen = try XCTUnwrap(StubServer.seen.first)
        XCTAssertEqual(seen.method, "GET")
        XCTAssertEqual(seen.url.path, "/api/v1/wishlists")
        XCTAssertEqual(seen.headers["Authorization"], "Bearer test-token")
    }

    func testCreatingPutsTheNameStaysAndTimestampsWithoutExtraFields() async throws {
        let list = Wishlist(
            id: "a", name: "Beach", createdAt: "2026-11-20T15:00:00Z",
            stays: [SavedStay(listingId: "l1", savedAt: "2026-11-20T15:01:00Z", available: true)]
        )
        try await api(.init(status: 201, body: "{}")).send(.create(list))
        let seen = try XCTUnwrap(StubServer.seen.first)
        XCTAssertEqual(seen.method, "PUT")
        XCTAssertEqual(seen.url.path, "/api/v1/wishlists/a")
        let json = try body()
        XCTAssertEqual(Set(json.keys), ["name", "created_at", "stays"])
        let stay = try XCTUnwrap((json["stays"] as? [[String: Any]])?.first)
        XCTAssertEqual(Set(stay.keys), ["listing_id", "saved_at"])
    }

    func testRenamePatchesTheName() async throws {
        try await api().send(.rename(id: "a", name: "Lake"))
        XCTAssertEqual(StubServer.seen.first?.method, "PATCH")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/wishlists/a")
        XCTAssertEqual(StubServer.seen.first?.json, ["name": "Lake"])
    }

    func testDeleteAndRemoveUseTheirRoutes() async throws {
        let api = api()
        try await api.send(.delete(id: "a"))
        try await api.send(.remove(listID: "a", listingID: "l1"))
        try await api.send(.removeEverywhere(listingID: "l1"))
        XCTAssertEqual(StubServer.seen.map(\.method), ["DELETE", "DELETE", "DELETE"])
        XCTAssertEqual(
            StubServer.seen.map(\.url.path),
            ["/api/v1/wishlists/a", "/api/v1/wishlists/a/listings/l1", "/api/v1/wishlists/listings/l1"]
        )
    }

    func testAddingPutsTheListingWithItsSavedTime() async throws {
        let saved = SavedStay(listingId: "l1", savedAt: "2026-11-20T15:01:00Z")
        try await api().send(.add(listID: "a", stay: saved))
        XCTAssertEqual(StubServer.seen.first?.method, "PUT")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/wishlists/a/listings/l1")
        XCTAssertEqual(StubServer.seen.first?.json, ["saved_at": "2026-11-20T15:01:00Z"])
    }

    func testAServerRefusalSurfacesItsCode() async {
        let reply = StubServer.Reply(status: 409, body: #"{"error":"full","code":"wishlist_full"}"#)
        do {
            try await api(reply).send(.add(listID: "a", stay: SavedStay(listingId: "l1")))
            XCTFail("expected a refusal")
        } catch let error as APIError {
            XCTAssertEqual(error.code, "wishlist_full")
            XCTAssertEqual(WishlistCopy.reason(for: error), WishlistCopy.listFull)
        } catch {
            XCTFail("unexpected \(error)")
        }
    }
}
