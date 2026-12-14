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
    let counterpartyId: String?
    let counterpartyName: String
    let counterpartyAvatarUrl: String?
    let lastMessageAt: String?
    let lastMessagePreview: String?
    let unreadCount: Int
    let counterpartyReplyMinutes: Int?
    var pinned: Bool
    let stayEnded: Bool
    let stay: Stay?
    let canDelete: Bool?

    var avatarURL: URL? { counterpartyAvatarUrl.flatMap { URL(string: $0) } }

    var stayLine: String {
        guard let stay else { return "No dates yet" }
        let labels = [
            "requested": "Requested", "confirmed": "Confirmed",
            "completed": "Completed", "cancelled": "Canceled", "declined": "Declined",
        ]
        return "\(Dates.shortRange(stay.startsOn, stay.endsOn)) · \(labels[stay.status] ?? stay.status)"
    }

    var replyPace: String? {
        guard let minutes = counterpartyReplyMinutes, minutes > 0 else { return nil }
        switch minutes {
        case ...5: return "within a few minutes"
        case ..<60: return "within \((minutes + 4) / 5 * 5) minutes"
        case 60: return "within an hour"
        case ..<360: return "within a few hours"
        case ..<1440: return "within a day"
        default: return "in a day or more"
        }
    }
}

extension Conversation {
    init(id: String, listingId: String, listingTitle: String, role: String, counterpartyName: String) {
        self.init(
            id: id,
            listingId: listingId,
            listingTitle: listingTitle,
            role: role,
            counterpartyId: nil,
            counterpartyName: counterpartyName,
            counterpartyAvatarUrl: nil,
            lastMessageAt: nil,
            lastMessagePreview: nil,
            unreadCount: 0,
            counterpartyReplyMinutes: nil,
            pinned: false,
            stayEnded: false,
            stay: nil,
            canDelete: false
        )
    }
}

struct MessagePage: Decodable {
    var messages: [ChatMessage]
    let hasMore: Bool
}

struct ChatMessage: Decodable, Identifiable, Equatable, Sendable {
    struct Reply: Decodable, Equatable, Sendable {
        let id: String?
        let senderRole: String?
        var body: String
    }

    struct Reaction: Decodable, Equatable, Sendable {
        let emoji: String
        let role: String?
    }

    let id: String
    let senderRole: String
    var body: String
    let createdAt: String
    var bookingId: String? = nil
    var replyTo: Reply? = nil
    var reactions: [Reaction]? = nil
    var automatic: Bool? = nil
    var `private`: Bool? = nil
    var details: String? = nil
    var removed: Bool? = nil
    var delivery: MessageDelivery? = nil
    var imageUrl: String? = nil
    var localPhoto: Data? = nil

    var isRemoved: Bool { removed == true }

    var photoURL: URL? { imageUrl.flatMap { $0.isEmpty ? nil : URL(string: $0) } }

    var hasPhoto: Bool { photoURL != nil || localPhoto != nil }

    var asRemovalNote: ChatMessage {
        var note = self
        note.body = ""
        note.details = nil
        note.reactions = []
        note.replyTo = nil
        note.imageUrl = nil
        note.localPhoto = nil
        note.removed = true
        return note
    }

    var isSystem: Bool { senderRole == "system" }

    var shownText: String {
        guard let details, !details.isEmpty else { return body }
        return details
    }
}
