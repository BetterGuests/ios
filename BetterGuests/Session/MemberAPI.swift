import Foundation

struct MemberAPI: Sendable {
    let client: APIClient
    let session: any SessionProvider

    func bookings() async throws -> [Booking] {
        try await get("api/v1/bookings", fixture: "fixture-bookings", as: BookingList.self).bookings
    }

    func booking(id: String) async throws -> Booking {
        if client.usesFixtures {
            guard let match = try await bookings().first(where: { $0.id == id }) else { throw APIError.notFound }
            return match
        }
        return try await get("api/v1/bookings/\(id)", fixture: "", as: Booking.self)
    }

    func stay(bookingID: String) async throws -> TripStay? {
        let stay = try await get("api/v1/bookings/\(bookingID)/stay", fixture: "fixture-stays", as: StayPayload.self)
        return stay.match(bookingID: bookingID)
    }

    func conversations() async throws -> [Conversation] {
        try await get("api/v1/conversations", fixture: "fixture-conversations", as: ConversationList.self).conversations
    }

    func messages(conversationID: String, before: String? = nil) async throws -> MessagePage {
        if client.usesFixtures {
            let threads = try await get("", fixture: "fixture-messages", as: [String: MessagePage].self)
            let key = before == nil ? conversationID : "\(conversationID):earlier"
            return threads[key] ?? MessagePage(messages: [], hasMore: false)
        }
        return try await get(
            "api/v1/conversations/\(conversationID)/messages",
            query: before.map { [URLQueryItem(name: "before", value: $0)] } ?? [],
            fixture: "",
            as: MessagePage.self
        )
    }

    func deleteMessage(conversationID: String, messageID: String) async throws {
        try requireSignIn()
        if isSample { return }
        try await client.send(
            .delete,
            "api/v1/conversations/\(conversationID)/messages/\(messageID)",
            token: await session.token()
        )
    }

    func deleteConversation(id: String) async throws {
        try requireSignIn()
        if isSample { return }
        try await client.send(.delete, "api/v1/conversations/\(id)", token: await session.token())
    }

    var isSample: Bool {
        #if DEBUG
        if session is SampleSession { return true }
        #endif
        return client.usesFixtures
    }

    func profile() async throws -> PublicProfile {
        try await get("api/v1/profile", fixture: "fixture-profile", as: PublicProfile.self)
    }

    func requireSignIn() throws {
        guard session.user != nil else { throw APIError.signedOut }
    }

    func get<Response: Decodable>(
        _ path: String,
        query: [URLQueryItem] = [],
        fixture: String,
        as type: Response.Type
    ) async throws -> Response {
        try requireSignIn()
        return try await client.get(path, query: query, token: await session.token(), fixture: fixture, as: type)
    }
}

enum Loadable<Value> {
    case loading
    case ready(Value)
    case failed
}
