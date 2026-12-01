import XCTest
@testable import BetterGuests

@MainActor
final class MessagingTests: XCTestCase {
    private final class Sent {
        var frames: [RealtimeFrame] = []
    }

    private let conversation = Conversation(
        id: "c1", listingId: "l1", listingTitle: "Quiet Loft", role: "guest", counterpartyName: "Jordan"
    )

    private func api(_ reply: StubServer.Reply) -> MemberAPI {
        MemberAPI(client: StubServer.client(reply), session: TokenSession())
    }

    private func message(_ id: String, role: String = "host", at: String = "2026-11-30T10:00:00Z") -> ChatMessage {
        ChatMessage(id: id, senderRole: role, body: id, createdAt: at)
    }

    private func messageJSON(_ id: String, role: String = "guest", body: String = "Hello") -> String {
        #"{"id":"\#(id)","conversation_id":"c1","sender_role":"\#(role)","body":"\#(body)","created_at":"2026-11-30T10:00:00Z","reactions":[]}"#
    }

    private func loadedModel(sent: Sent = Sent()) async -> ThreadModel {
        let client = StubServer.client(.init(body: #"{"messages":[\#(messageJSON("m1", role: "host"))],"has_more":true}"#))
        let model = ThreadModel(
            conversation: conversation,
            api: MemberAPI(client: client, session: TokenSession()),
            emit: { sent.frames.append($0) },
            wait: { _ in }
        )
        await model.load()
        return model
    }

    func testSendingPostsTheIDBodyAndReplyTarget() async throws {
        let api = api(.init(status: 201, body: messageJSON("abc")))
        _ = try await api.sendMessage(
            OutgoingMessage(id: "abc", body: "Hello", replyToId: "m9"), conversationID: "c1", role: "guest"
        )
        let seen = try XCTUnwrap(StubServer.seen.first)
        XCTAssertEqual(seen.method, "POST")
        XCTAssertEqual(seen.url.path, "/api/v1/conversations/c1/messages")
        XCTAssertEqual(seen.json, ["id": "abc", "body": "Hello", "reply_to_id": "m9"])
    }

    func testAMessageWithoutAReplyLeavesTheFieldOut() async throws {
        let api = api(.init(status: 201, body: messageJSON("abc")))
        _ = try await api.sendMessage(
            OutgoingMessage(id: "abc", body: "Hello", replyToId: nil), conversationID: "c1", role: "guest"
        )
        XCTAssertEqual(StubServer.seen.first?.json, ["id": "abc", "body": "Hello"])
    }

    func testPinReadReactAndOpenUseTheServerRoutes() async throws {
        var member = api(.init(status: 204))
        try await member.setPinned(true, conversationID: "c1")
        XCTAssertEqual(StubServer.seen.first?.method, "PUT")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/conversations/c1/pin")
        XCTAssertEqual(StubServer.seen.first.map { String(decoding: $0.body, as: UTF8.self) }, #"{"pinned":true}"#)

        member = api(.init(status: 204))
        try await member.markRead(conversationID: "c1")
        XCTAssertEqual(StubServer.seen.first?.method, "POST")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/conversations/c1/read")

        member = api(.init(body: #"{"reactions":[{"emoji":"👍","role":"guest"}]}"#))
        let reactions = try await member.toggleReaction("👍", conversationID: "c1", messageID: "m1")
        XCTAssertEqual(reactions, [ChatMessage.Reaction(emoji: "👍", role: "guest")])
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/conversations/c1/messages/m1/reactions")
        XCTAssertEqual(StubServer.seen.first?.json, ["emoji": "👍"])

        member = api(.init(status: 404))
        _ = try? await member.openConversation(listingID: "l1")
        XCTAssertEqual(StubServer.seen.first?.url.path, "/api/v1/conversations")
        XCTAssertEqual(StubServer.seen.first?.json, ["listing_id": "l1"])
    }

    func testEarlierMessagesAskBeforeTheOldestOne() async {
        let model = await loadedModel()
        StubServer.seen = []
        StubServer.reply = .init(body: #"{"messages":[],"has_more":false}"#)
        await model.loadEarlier()
        XCTAssertEqual(StubServer.seen.first?.url.query, "before=2026-11-30T10:00:00Z")
        guard case .ready(let page) = model.page else { return XCTFail("expected a loaded thread") }
        XCTAssertFalse(page.hasMore)
        XCTAssertEqual(page.messages.map(\.id), ["m1"])
    }

    func testOpeningAThreadMarksItRead() async {
        _ = await loadedModel()
        XCTAssertEqual(StubServer.seen.map(\.url.path), [
            "/api/v1/conversations/c1/messages", "/api/v1/conversations/c1/read",
        ])
    }

    func testARefusedMessageComesBackToTheDraft() async {
        let model = await loadedModel()
        StubServer.seen = []
        StubServer.reply = .init(status: 422, body: #"{"error":"keep it on Better Guests"}"#)
        await model.send("call me")?.value
        XCTAssertEqual(model.handedBack, "call me")
        XCTAssertEqual(model.messages.map(\.id), ["m1"])
        XCTAssertEqual(StubServer.seen.count, 1)
    }

    func testAServerFaultIsRetriedThenMarkedUnsent() async {
        let model = await loadedModel()
        StubServer.seen = []
        StubServer.reply = .init(status: 502)
        await model.send("hello")?.value
        XCTAssertEqual(StubServer.seen.count, ThreadLog.maximumAttempts)
        XCTAssertEqual(model.messages.last?.delivery, .failed)
        let ids = Set(StubServer.seen.compactMap { $0.json?["id"] })
        XCTAssertEqual(ids.count, 1)
    }

    func testTheEchoOfAPendingMessageReplacesIt() {
        var pending = message("m2", role: "guest")
        pending.delivery = .sending
        let merged = ThreadLog.merge([message("m1"), pending], [message("m2", role: "guest")])
        XCTAssertEqual(merged.map(\.id), ["m1", "m2"])
        XCTAssertNil(merged.last?.delivery)
        XCTAssertNil(ThreadLog.merge(merged, [pending]).last?.delivery)
    }

    func testCatchingUpDropsDeletedMessagesButKeepsOlderAndPendingOnes() {
        var pending = message("p", at: "2026-11-30T09:00:00Z")
        pending.delivery = .failed
        let current = [
            message("old", at: "2026-11-01T10:00:00Z"),
            message("gone", at: "2026-11-30T11:00:00Z"),
            message("kept", at: "2026-11-30T12:00:00Z"),
            pending,
        ]
        let latest = [message("first", at: "2026-11-30T10:00:00Z"), message("kept", at: "2026-11-30T12:00:00Z")]
        XCTAssertEqual(
            ThreadLog.reconcile(current, latest: latest, hasMore: true).map(\.id),
            ["old", "first", "kept", "p"]
        )
        XCTAssertEqual(
            ThreadLog.reconcile(current, latest: latest, hasMore: false).map(\.id),
            ["first", "kept", "p"]
        )
    }

    func testReactionsToggleOnlyYourOwnAndGroupByEmoji() {
        let theirs = ChatMessage.Reaction(emoji: "👍", role: "host")
        let added = ThreadLog.toggled([theirs], emoji: "👍", role: "guest")
        XCTAssertEqual(ThreadLog.groups(added, viewer: "guest"), [ReactionGroup(emoji: "👍", count: 2, isMine: true)])
        XCTAssertEqual(ThreadLog.toggled(added, emoji: "👍", role: "guest"), [theirs])
    }

    func testTypingPingsAtMostEveryThreeSecondsAndStopsOnce() {
        var pinger = TypingPinger()
        let start = Date(timeIntervalSince1970: 0)
        XCTAssertEqual(pinger.next("h", now: start), .typing)
        XCTAssertNil(pinger.next("he", now: start.addingTimeInterval(2)))
        XCTAssertEqual(pinger.next("hel", now: start.addingTimeInterval(3)), .typing)
        XCTAssertEqual(pinger.next(" ", now: start.addingTimeInterval(4)), .idle)
        XCTAssertNil(pinger.stop())
    }

    func testTypingIsSharedOnlyWhileTheOtherPersonIsInTheChat() async {
        let sent = Sent()
        let model = await loadedModel(sent: sent)
        model.draftChanged("h")
        XCTAssertTrue(sent.frames.isEmpty)
        await model.handle(.presence(conversationID: "c1", role: "host", here: true))
        model.draftChanged("he")
        XCTAssertEqual(sent.frames, [.typing(conversationID: "c1", idle: false)])
        model.leave()
        XCTAssertEqual(Array(sent.frames.suffix(2)), [.typing(conversationID: "c1", idle: true), .focus(conversationID: nil)])
    }

    func testOnlyTheOtherPersonTypingShowsTheDots() async {
        let model = await loadedModel()
        await model.handle(.typing(conversationID: "c1", role: "guest", idle: false))
        XCTAssertFalse(model.theyAreTyping)
        await model.handle(.typing(conversationID: "other", role: "host", idle: false))
        XCTAssertFalse(model.theyAreTyping)
        await model.handle(.typing(conversationID: "c1", role: "host", idle: false))
        XCTAssertTrue(model.theyAreTyping)
        await model.handle(.typing(conversationID: "c1", role: "host", idle: true))
        XCTAssertFalse(model.theyAreTyping)
    }

    func testRealtimeFramesParseAndEncode() {
        func parse(_ text: String) -> RealtimeEvent? { RealtimeEvent.parse(Data(text.utf8)) }
        XCTAssertEqual(parse(#"{"type":"ready"}"#), .ready)
        XCTAssertEqual(
            parse(#"{"type":"message_deleted","data":{"conversation_id":"c1","message_id":"m1"}}"#),
            .messageDeleted(conversationID: "c1", messageID: "m1")
        )
        XCTAssertEqual(
            parse(#"{"type":"typing","data":{"conversation_id":"c1","role":"host"}}"#),
            .typing(conversationID: "c1", role: "host", idle: false)
        )
        XCTAssertEqual(
            parse(#"{"type":"message","data":{"conversation_id":"c1","message":\#(messageJSON("m2"))}}"#),
            .message(
                conversationID: "c1",
                ChatMessage(id: "m2", senderRole: "guest", body: "Hello", createdAt: "2026-11-30T10:00:00Z", reactions: [])
            )
        )
        XCTAssertNil(parse("not json"))
        XCTAssertEqual(
            RealtimeFrame.focus(conversationID: "c1").text,
            #"{"data":{"topic":"conversation:c1"},"type":"focus"}"#
        )
        XCTAssertEqual(
            RealtimeFrame.typing(conversationID: "c1", idle: true).text,
            #"{"data":{"conversation_id":"c1","idle":true},"type":"typing"}"#
        )
    }

    func testTheSocketAddressFollowsTheServerScheme() throws {
        let secure = try XCTUnwrap(URL(string: "https://api.example.com"))
        let local = try XCTUnwrap(URL(string: "http://localhost:8080"))
        XCTAssertEqual(RealtimeClient.socketURL(for: secure)?.absoluteString, "wss://api.example.com/api/v1/realtime")
        XCTAssertEqual(RealtimeClient.socketURL(for: local)?.absoluteString, "ws://localhost:8080/api/v1/realtime")
        XCTAssertEqual(Backoff.seconds(attempt: 0, roll: 1), 1, accuracy: 0.001)
        XCTAssertEqual(Backoff.seconds(attempt: 20, roll: 0), 21, accuracy: 0.001)
    }

    func testDeletedMessagesLeaveNoPendingReply() async {
        let model = await loadedModel()
        model.replyingTo = model.messages.first
        model.edit { $0.removeAll() }
        XCTAssertNil(model.replyingTo)
    }

    func testPrivateDetailsReplaceTheSealedBody() {
        var sealed = message("m1")
        sealed.details = "Door code 4821"
        XCTAssertEqual(sealed.shownText, "Door code 4821")
    }
}
