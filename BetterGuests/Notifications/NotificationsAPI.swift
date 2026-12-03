import SwiftUI

struct TripNotification: Decodable, Equatable, Identifiable, Sendable {
    let id: String
    let bookingId: String
    let role: String
    let kind: String
    let title: String
    var readAt: String? = nil
    var body: String? = nil
    var createdAt: String? = nil

    var isUnread: Bool { readAt == nil }
}

struct NotificationInbox: Decodable {
    let notifications: [TripNotification]?
    var unreadCount: Int? = nil
}

extension MemberAPI {
    func notificationInbox() async throws -> NotificationInbox {
        try await get("api/v1/notifications", fixture: "fixture-notifications", as: NotificationInbox.self)
    }

    func markAllNotificationsRead() async throws {
        try requireSignIn()
        if isSample { return }
        try await client.send(.post, "api/v1/notifications/read", token: await session.token())
    }

    func markNotificationRead(id: String) async throws {
        try requireSignIn()
        if isSample { return }
        try await client.send(.post, "api/v1/notifications/\(id)/read", token: await session.token())
    }
}
