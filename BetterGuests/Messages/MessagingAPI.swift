import Foundation

struct OpenConversationRequest: Encodable {
    var bookingId: String?
    var listingId: String?
}

private struct PinRequest: Encodable {
    let pinned: Bool
}

private struct ReactionRequest: Encodable {
    let emoji: String
}

private struct ReactionList: Decodable {
    let reactions: [ChatMessage.Reaction]?
}

extension MemberAPI {
    func openConversation(bookingID: String) async throws -> Conversation {
        try await openConversation(OpenConversationRequest(bookingId: bookingID))
    }

    func openConversation(listingID: String) async throws -> Conversation {
        try await openConversation(OpenConversationRequest(listingId: listingID))
    }

    func sendMessage(
        _ outgoing: OutgoingMessage,
        conversationID: String,
        role: String,
        replyTo: ChatMessage.Reply? = nil
    ) async throws -> ChatMessage {
        try requireSignIn()
        if isSample {
            return ChatMessage(
                id: outgoing.id,
                senderRole: role,
                body: outgoing.body,
                createdAt: Date.now.formatted(.iso8601),
                replyTo: replyTo
            )
        }
        return try await client.send(
            .post,
            "api/v1/conversations/\(conversationID)/messages",
            body: outgoing,
            token: await session.token()
        )
    }

    func toggleReaction(
        _ emoji: String,
        conversationID: String,
        messageID: String
    ) async throws -> [ChatMessage.Reaction]? {
        try requireSignIn()
        if isSample { return nil }
        let reply: ReactionList = try await client.send(
            .post,
            "api/v1/conversations/\(conversationID)/messages/\(messageID)/reactions",
            body: ReactionRequest(emoji: emoji),
            token: await session.token()
        )
        return reply.reactions ?? []
    }

    func setPinned(_ pinned: Bool, conversationID: String) async throws {
        try requireSignIn()
        if isSample { return }
        try await client.send(
            .put,
            "api/v1/conversations/\(conversationID)/pin",
            body: PinRequest(pinned: pinned),
            token: await session.token()
        )
    }

    func markRead(conversationID: String) async throws {
        try requireSignIn()
        if isSample { return }
        try await client.send(.post, "api/v1/conversations/\(conversationID)/read", token: await session.token())
    }

    private func openConversation(_ target: OpenConversationRequest) async throws -> Conversation {
        try requireSignIn()
        if isSample { return try await sampleConversation(target) }
        return try await client.send(.post, "api/v1/conversations", body: target, token: await session.token())
    }

    private func sampleConversation(_ target: OpenConversationRequest) async throws -> Conversation {
        let all = try await conversations()
        if let id = target.bookingId, let match = all.first(where: { $0.stay?.bookingId == id }) { return match }
        if let id = target.listingId {
            if let match = all.first(where: { $0.listingId == id && $0.role == "guest" }) { return match }
            let listing = try await client.listing(id: id)
            return Conversation(
                id: "c-new-\(id)",
                listingId: id,
                listingTitle: listing.title,
                role: "guest",
                counterpartyName: listing.host
            )
        }
        throw APIError.notFound
    }
}
