import Foundation

enum RealtimeEvent: Equatable, Sendable {
    case ready
    case message(conversationID: String, ChatMessage)
    case messageDeleted(conversationID: String, messageID: String)
    case reactions(conversationID: String, messageID: String, [ChatMessage.Reaction])
    case typing(conversationID: String, role: String, idle: Bool)
    case presence(conversationID: String, role: String, here: Bool)
    case booking
    case other(String)

    var changesInbox: Bool {
        switch self {
        case .ready, .message, .messageDeleted, .booking: true
        case .reactions, .typing, .presence, .other: false
        }
    }

    private struct Head: Decodable {
        let type: String
    }

    private struct Frame<Payload: Decodable>: Decodable {
        let data: Payload
    }

    private struct MessageData: Decodable {
        let conversationId: String
        let message: ChatMessage
    }

    private struct DeletedData: Decodable {
        let conversationId: String
        let messageId: String
    }

    private struct ReactionsData: Decodable {
        let conversationId: String
        let messageId: String
        let reactions: [ChatMessage.Reaction]?
    }

    private struct TypingData: Decodable {
        let conversationId: String
        let role: String
        let idle: Bool?
    }

    private struct PresenceData: Decodable {
        let conversationId: String
        let role: String
        let here: Bool
    }

    static func parse(_ text: Data) -> RealtimeEvent? {
        let decoder = JSONDecoder.betterGuests
        guard let type = try? decoder.decode(Head.self, from: text).type else { return nil }
        func payload<Payload: Decodable>(_ kind: Payload.Type) -> Payload? {
            try? decoder.decode(Frame<Payload>.self, from: text).data
        }
        switch type {
        case "ready":
            return .ready
        case "booking":
            return .booking
        case "message":
            return payload(MessageData.self).map { .message(conversationID: $0.conversationId, $0.message) }
        case "message_deleted":
            return payload(DeletedData.self).map { .messageDeleted(conversationID: $0.conversationId, messageID: $0.messageId) }
        case "reactions":
            return payload(ReactionsData.self).map {
                .reactions(conversationID: $0.conversationId, messageID: $0.messageId, $0.reactions ?? [])
            }
        case "typing":
            return payload(TypingData.self).map {
                .typing(conversationID: $0.conversationId, role: $0.role, idle: $0.idle ?? false)
            }
        case "presence":
            return payload(PresenceData.self).map {
                .presence(conversationID: $0.conversationId, role: $0.role, here: $0.here)
            }
        default:
            return .other(type)
        }
    }
}

enum RealtimeFrame: Equatable, Sendable {
    case auth(token: String)
    case focus(conversationID: String?)
    case typing(conversationID: String, idle: Bool)

    var text: String {
        let object: [String: Any] = switch self {
        case .auth(let token):
            ["type": "auth", "token": token]
        case .focus(let id):
            ["type": "focus", "data": ["topic": id.map { "conversation:\($0)" } ?? ""]]
        case .typing(let id, let idle):
            ["type": "typing", "data": ["conversation_id": id, "idle": idle] as [String: Any]]
        }
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }
}

enum Backoff {
    private static let base = 1.0
    private static let ceiling = 30.0
    private static let jitter = 0.3

    static func seconds(attempt: Int, roll: Double) -> Double {
        let delay = min(ceiling, base * pow(2, Double(attempt)))
        return delay * (1 - jitter + roll * jitter)
    }
}
