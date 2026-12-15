import Foundation

enum MessageDelivery: String, Decodable, Sendable {
    case sending, failed
}

struct OutgoingMessage: Encodable, Equatable, Sendable {
    let id: String
    let body: String
    let replyToId: String?
    var imageKey: String? = nil
}

struct ReactionGroup: Equatable, Identifiable {
    let emoji: String
    let count: Int
    let isMine: Bool

    var id: String { emoji }
}

enum ThreadLog {
    static let maximumBody = 4000
    static let maximumAttempts = 4
    static let reactionChoices = ["👍", "❤️", "😂", "😮", "😢", "🙏"]

    static func merge(_ current: [ChatMessage], _ incoming: [ChatMessage]) -> [ChatMessage] {
        var byID = Dictionary(current.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        for message in incoming {
            if let known = byID[message.id], known.delivery == nil, message.delivery != nil { continue }
            byID[message.id] = message
        }
        return ordered(Array(byID.values))
    }

    static func reconcile(_ current: [ChatMessage], latest: [ChatMessage], hasMore: Bool) -> [ChatMessage] {
        let oldest = latest.first?.createdAt
        let kept = current.filter { message in
            if message.delivery != nil { return !latest.contains { $0.id == message.id } }
            guard hasMore, let oldest else { return false }
            return isEarlier(message.createdAt, than: oldest)
        }
        return merge(kept, latest)
    }

    static func toggled(_ reactions: [ChatMessage.Reaction], emoji: String, role: String) -> [ChatMessage.Reaction] {
        let mine = ChatMessage.Reaction(emoji: emoji, role: role)
        return reactions.contains(mine) ? reactions.filter { $0 != mine } : reactions + [mine]
    }

    static func groups(_ reactions: [ChatMessage.Reaction], viewer: String) -> [ReactionGroup] {
        var order: [String] = []
        for reaction in reactions where !order.contains(reaction.emoji) { order.append(reaction.emoji) }
        return order.map { emoji in
            let matching = reactions.filter { $0.emoji == emoji }
            return ReactionGroup(emoji: emoji, count: matching.count, isMine: matching.contains { $0.role == viewer })
        }
    }

    static func isRefusedContent(_ error: any Error) -> Bool {
        (error as? APIError)?.status == 422
    }

    static func isRetryable(_ error: any Error) -> Bool {
        guard let error = error as? APIError else { return false }
        if error == .offline { return true }
        guard let status = error.status else { return false }
        return status == 408 || status == 429 || status >= 500
    }

    static func retryDelay(attempt: Int) -> Double {
        min(8, pow(2, Double(max(0, attempt - 1))))
    }

    private static func ordered(_ messages: [ChatMessage]) -> [ChatMessage] {
        let confirmed = messages.filter { $0.delivery == nil }.sorted(by: isBefore)
        let pending = messages.filter { $0.delivery != nil }.sorted(by: isBefore)
        return confirmed + pending
    }

    private static func isBefore(_ first: ChatMessage, _ second: ChatMessage) -> Bool {
        if first.createdAt == second.createdAt { return first.id < second.id }
        return isEarlier(first.createdAt, than: second.createdAt)
    }

    private static func isEarlier(_ first: String, than second: String) -> Bool {
        guard let a = Dates.instant(first), let b = Dates.instant(second), a != b else { return first < second }
        return a < b
    }
}

enum TypingSignal: Equatable {
    case typing, idle
}

struct TypingPinger {
    static let interval: TimeInterval = 3

    private var lastPing: Date?
    private var isShowing = false

    mutating func next(_ draft: String, now: Date) -> TypingSignal? {
        if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return stop() }
        if let lastPing, now.timeIntervalSince(lastPing) < Self.interval { return nil }
        lastPing = now
        isShowing = true
        return .typing
    }

    mutating func stop() -> TypingSignal? {
        let wasShowing = isShowing
        reset()
        return wasShowing ? .idle : nil
    }

    mutating func reset() {
        lastPing = nil
        isShowing = false
    }
}
