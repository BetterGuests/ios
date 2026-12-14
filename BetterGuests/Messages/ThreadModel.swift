import BetterGuestsUI
import Foundation
import Observation

@MainActor
@Observable
final class ThreadModel {
    let conversation: Conversation

    private(set) var page = Loadable<MessagePage>.loading
    private(set) var isLoadingEarlier = false
    private(set) var theyAreTyping = false
    private(set) var arrivals = 0
    private(set) var ownSends = 0
    private(set) var handedBack: String?
    private(set) var isMissing = false
    var replyingTo: ChatMessage?

    @ObservationIgnored private let api: MemberAPI
    @ObservationIgnored private let emit: (RealtimeFrame) -> Void
    @ObservationIgnored private let wait: (Double) async -> Void
    @ObservationIgnored private var outbox: [String: OutgoingMessage] = [:]
    @ObservationIgnored private var photos: [String: Data] = [:]
    @ObservationIgnored private var pinger = TypingPinger()
    @ObservationIgnored private var theyAreHere = false
    @ObservationIgnored private var typingTimeout: Task<Void, Never>?

    static let typingVisible = Duration.seconds(6)

    init(
        conversation: Conversation,
        api: MemberAPI,
        emit: @escaping (RealtimeFrame) -> Void = { _ in },
        wait: @escaping (Double) async -> Void = { try? await Task.sleep(for: .seconds($0)) }
    ) {
        self.conversation = conversation
        self.api = api
        self.emit = emit
        self.wait = wait
    }

    var messages: [ChatMessage] {
        guard case .ready(let page) = page else { return [] }
        return page.messages
    }

    func isMine(_ message: ChatMessage) -> Bool {
        message.senderRole == conversation.role
    }

    func load() async {
        if case .failed = page { page = .loading }
        do {
            var latest = try await api.messages(conversationID: conversation.id)
            latest.messages = ThreadLog.merge(messages.filter { $0.delivery != nil }, latest.messages)
            page = .ready(latest)
            await acknowledge()
        } catch is CancellationError {
        } catch let error as APIError where error.status == 400 || error.status == 404 {
            isMissing = true
        } catch {
            page = .failed
        }
    }

    func catchUp() async {
        guard case .ready = page, let latest = try? await api.messages(conversationID: conversation.id),
              case .ready(var shown) = page else { return }
        shown.messages = ThreadLog.reconcile(shown.messages, latest: latest.messages, hasMore: latest.hasMore)
        page = .ready(shown)
    }

    @discardableResult
    func loadEarlier() async -> String? {
        guard !isLoadingEarlier, let oldest = messages.first(where: { $0.delivery == nil }) else { return nil }
        isLoadingEarlier = true
        defer { isLoadingEarlier = false }
        do {
            let earlier = try await api.messages(conversationID: conversation.id, before: oldest.createdAt)
            guard case .ready(let shown) = page else { return nil }
            page = .ready(MessagePage(
                messages: ThreadLog.merge(shown.messages, earlier.messages),
                hasMore: earlier.hasMore
            ))
            return oldest.id
        } catch is CancellationError {
        } catch {
            BGErrorToast.show("Earlier messages did not load. Try again.")
        }
        return nil
    }

    @discardableResult
    func send(_ draft: String) -> Task<Void, Never>? {
        let body = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, body.count <= ThreadLog.maximumBody, case .ready = page else { return nil }
        let target = replyingTo
        let outgoing = OutgoingMessage(id: UUID().uuidString.lowercased(), body: body, replyToId: target?.id)
        let pending = ChatMessage(
            id: outgoing.id,
            senderRole: conversation.role,
            body: body,
            createdAt: Date.now.formatted(.iso8601),
            replyTo: target.map {
                ChatMessage.Reply(id: $0.id, senderRole: $0.senderRole, body: String($0.body.prefix(200)))
            },
            delivery: .sending
        )
        outbox[outgoing.id] = outgoing
        replyingTo = nil
        handedBack = nil
        pinger.reset()
        edit { $0 = ThreadLog.merge($0, [pending]) }
        ownSends += 1
        return Task { await deliver(outgoing, replyTo: pending.replyTo) }
    }

    @discardableResult
    func sendPhoto(_ jpeg: Data) -> Task<Void, Never>? {
        guard !jpeg.isEmpty, jpeg.count <= ChatPhoto.maximumBytes, case .ready = page else { return nil }
        let id = UUID().uuidString.lowercased()
        let pending = ChatMessage(
            id: id,
            senderRole: conversation.role,
            body: "",
            createdAt: Date.now.formatted(.iso8601),
            delivery: .sending,
            localPhoto: jpeg
        )
        photos[id] = jpeg
        handedBack = nil
        edit { $0 = ThreadLog.merge($0, [pending]) }
        ownSends += 1
        return Task { await deliverPhoto(id) }
    }

    @discardableResult
    func retry(_ id: String) -> Task<Void, Never>? {
        if outbox[id] == nil, photos[id] != nil {
            setDelivery(.sending, id: id)
            return Task { await deliverPhoto(id) }
        }
        guard let outgoing = outbox[id] else { return nil }
        let replyTo = messages.first { $0.id == id }?.replyTo
        setDelivery(.sending, id: id)
        return Task { await deliver(outgoing, replyTo: replyTo) }
    }

    func discard(_ id: String) {
        outbox[id] = nil
        photos[id] = nil
    }

    func react(_ message: ChatMessage, with emoji: String) async {
        guard message.delivery == nil else { return }
        let before = messages.first { $0.id == message.id }?.reactions ?? []
        setReactions(ThreadLog.toggled(before, emoji: emoji, role: conversation.role), id: message.id)
        do {
            if let saved = try await api.toggleReaction(emoji, conversationID: conversation.id, messageID: message.id) {
                setReactions(saved, id: message.id)
            }
        } catch is CancellationError {
        } catch {
            setReactions(before, id: message.id)
            BGErrorToast.show("That reaction did not save. Try again.")
        }
    }

    func handle(_ event: RealtimeEvent) async {
        switch event {
        case .ready:
            theyAreHere = false
            pinger.reset()
            announce(here: true)
            await catchUp()
        case .presence(conversation.id, let role, let here) where role != conversation.role:
            theyAreHere = here
            pinger.reset()
            if !here { stopTheirTyping() }
        case .typing(conversation.id, let role, let idle) where role != conversation.role:
            if idle { stopTheirTyping() } else { heardTyping() }
        case .reactions(conversation.id, let messageID, let reactions):
            setReactions(reactions, id: messageID)
        case .message(conversation.id, let message):
            await receive(message)
        default:
            break
        }
    }

    func edit(_ change: (inout [ChatMessage]) -> Void) {
        guard case .ready(var shown) = page else { return }
        change(&shown.messages)
        page = .ready(shown)
        if let target = replyingTo, !shown.messages.contains(where: { $0.id == target.id && !$0.isRemoved }) {
            replyingTo = nil
        }
    }

    func draftChanged(_ draft: String, now: Date = .now) {
        guard theyAreHere else { return }
        share(pinger.next(draft, now: now))
    }

    func announce(here: Bool) {
        emit(.focus(conversationID: here ? conversation.id : nil))
    }

    func leave() {
        share(pinger.stop())
        announce(here: false)
        typingTimeout?.cancel()
    }

    func showSampleTyping() {
        theyAreTyping = true
    }

    private func share(_ signal: TypingSignal?) {
        guard let signal else { return }
        emit(.typing(conversationID: conversation.id, idle: signal == .idle))
    }

    private func heardTyping() {
        theyAreTyping = true
        typingTimeout?.cancel()
        typingTimeout = Task {
            try? await Task.sleep(for: Self.typingVisible)
            if !Task.isCancelled { theyAreTyping = false }
        }
    }

    private func stopTheirTyping() {
        typingTimeout?.cancel()
        theyAreTyping = false
    }

    private func receive(_ message: ChatMessage) async {
        let isPrivate = message.private == true
        if messages.contains(where: { $0.id == message.id }) {
            if !isPrivate { edit { $0 = ThreadLog.merge($0, [message]) } }
            return
        }
        let fromThem = !message.isSystem && !isMine(message)
        if fromThem { stopTheirTyping() }
        edit { $0 = ThreadLog.merge($0, [message]) }
        arrivals += 1
        if fromThem { await acknowledge() }
        if isPrivate { await catchUp() }
    }

    private func acknowledge() async {
        try? await api.markRead(conversationID: conversation.id)
    }

    private func deliver(_ outgoing: OutgoingMessage, replyTo: ChatMessage.Reply?, attempt: Int = 1) async {
        do {
            let sent = try await api.sendMessage(
                outgoing,
                conversationID: conversation.id,
                role: conversation.role,
                replyTo: replyTo
            )
            outbox[outgoing.id] = nil
            var shown = sent
            if !shown.hasPhoto, outgoing.imageKey != nil {
                shown.localPhoto = messages.first { $0.id == outgoing.id }?.localPhoto
            }
            edit { $0 = ThreadLog.merge($0, [shown]) }
        } catch {
            if ThreadLog.isRetryable(error), attempt < ThreadLog.maximumAttempts {
                await wait(ThreadLog.retryDelay(attempt: attempt))
                guard outbox[outgoing.id] != nil else { return }
                await deliver(outgoing, replyTo: replyTo, attempt: attempt + 1)
            } else if ThreadLog.isRefusedContent(error) {
                outbox[outgoing.id] = nil
                edit { $0.removeAll { $0.id == outgoing.id } }
                if !outgoing.body.isEmpty { handedBack = outgoing.body }
                BGErrorToast.show(APIError.reason(for: error))
            } else {
                setDelivery(.failed, id: outgoing.id)
                BGErrorToast.show(APIError.reason(for: error))
            }
        }
    }

    private func deliverPhoto(_ id: String) async {
        guard let jpeg = photos[id] else { return }
        do {
            let key = try await api.uploadChatPhoto(jpeg, conversationID: conversation.id)
            guard photos.removeValue(forKey: id) != nil else { return }
            let outgoing = OutgoingMessage(id: id, body: "", replyToId: nil, imageKey: key)
            outbox[id] = outgoing
            await deliver(outgoing, replyTo: nil)
        } catch is CancellationError {
        } catch {
            if ThreadLog.isRefusedContent(error) {
                photos[id] = nil
                edit { $0.removeAll { $0.id == id } }
            } else {
                setDelivery(.failed, id: id)
            }
            BGErrorToast.show(APIError.reason(for: error))
        }
    }

    private func setDelivery(_ delivery: MessageDelivery, id: String) {
        edit { messages in
            for index in messages.indices where messages[index].id == id && messages[index].delivery != nil {
                messages[index].delivery = delivery
            }
        }
    }

    private func setReactions(_ reactions: [ChatMessage.Reaction], id: String) {
        edit { messages in
            for index in messages.indices where messages[index].id == id {
                messages[index].reactions = reactions
            }
        }
    }
}

@MainActor
enum MessageDrafts {
    private static var drafts: [String: String] = [:]

    static func read(_ conversationID: String) -> String { drafts[conversationID] ?? "" }
    static func write(_ draft: String, for conversationID: String) { drafts[conversationID] = draft }
    static func clear() { drafts = [:] }
}
