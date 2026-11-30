import Foundation

struct ConversationList: Decodable {
    let conversations: [Conversation]
}

struct Conversation: Decodable, Identifiable, Hashable {
    struct Stay: Decodable, Hashable {
        let bookingId: String
        let startsOn: String
        let endsOn: String
        let status: String
    }

    let id: String
    let listingId: String
    let listingTitle: String
    let role: String
    let counterpartyName: String
    let counterpartyAvatarUrl: String?
    let lastMessageAt: String?
    let lastMessagePreview: String?
    let unreadCount: Int
    let counterpartyReplyMinutes: Int?
    let pinned: Bool
    let stayEnded: Bool
    let stay: Stay?

    var avatarURL: URL? { counterpartyAvatarUrl.flatMap { URL(string: $0) } }

    var stayLine: String {
        guard let stay else { return "No dates yet" }
        let labels = [
            "requested": "Requested", "pending": "Awaiting payment", "confirmed": "Confirmed",
            "completed": "Completed", "cancelled": "Canceled", "declined": "Declined",
        ]
        return "\(Dates.shortRange(stay.startsOn, stay.endsOn)) · \(labels[stay.status] ?? stay.status)"
    }

    var replyPace: String? {
        guard let minutes = counterpartyReplyMinutes, minutes > 0 else { return nil }
        if minutes < 60 { return "within an hour" }
        if minutes < 1440 { return "within \(Int((Double(minutes) / 60).rounded(.up))) hours" }
        return "in a day or more"
    }
}

struct MessagePage: Decodable {
    let messages: [ChatMessage]
    let hasMore: Bool
}

struct ChatMessage: Decodable, Identifiable {
    struct Reply: Decodable {
        let body: String
    }

    struct Reaction: Decodable {
        let emoji: String
    }

    let id: String
    let senderRole: String
    let body: String
    let createdAt: String
    let bookingId: String?
    let replyTo: Reply?
    let reactions: [Reaction]?
    let automatic: Bool?
    let `private`: Bool?
    let details: String?

    var isSystem: Bool { senderRole == "system" }

    var shownText: String {
        guard let details, !details.isEmpty else { return body }
        return "\(body)\n\n\(details)"
    }

    var reactionCounts: [(emoji: String, count: Int)] {
        let all = (reactions ?? []).map(\.emoji)
        return Set(all).sorted().map { emoji in (emoji, all.filter { $0 == emoji }.count) }
    }
}
