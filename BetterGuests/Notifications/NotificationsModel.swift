import Foundation
import Observation

@MainActor
@Observable
final class NotificationsModel {
    private(set) var items: [TripNotification] = []
    private(set) var unreadCount = 0
    private(set) var unreadMessages = 0
    private(set) var hasLoaded = false
    private(set) var loadFailed = false
    private(set) var banner: TripNotification?

    @ObservationIgnored private var seen: Set<String> = []

    func unread(role: String) -> Int {
        items.filter { $0.isUnread && $0.role == role }.count
    }

    func refresh(api: MemberAPI) async {
        do {
            let inbox = try await api.notificationInbox()
            let fresh = inbox.notifications ?? []
            let arrived = fresh.first { $0.isUnread && !seen.contains($0.id) }
            if hasLoaded, let arrived { banner = arrived }
            seen.formUnion(fresh.map(\.id))
            items = fresh
            unreadCount = inbox.unreadCount ?? fresh.filter(\.isUnread).count
            hasLoaded = true
            loadFailed = false
        } catch {
            if !hasLoaded { loadFailed = true }
        }
        if let conversations = try? await api.conversations() {
            unreadMessages = conversations.reduce(0) { $0 + $1.unreadCount }
        }
    }

    func markRead(_ notification: TripNotification, api: MemberAPI) async {
        guard notification.isUnread else { return }
        setRead(ids: [notification.id])
        if banner?.id == notification.id { banner = nil }
        do {
            try await api.markNotificationRead(id: notification.id)
        } catch {
            await refresh(api: api)
        }
    }

    func markAllRead(api: MemberAPI) async {
        setRead(ids: Set(items.map(\.id)))
        banner = nil
        do {
            try await api.markAllNotificationsRead()
        } catch {
            await refresh(api: api)
        }
    }

    func dismissBanner() { banner = nil }

    func reset() {
        items = []
        unreadCount = 0
        unreadMessages = 0
        hasLoaded = false
        loadFailed = false
        banner = nil
        seen = []
    }

    private func setRead(ids: Set<String>) {
        let stamp = ISO8601DateFormatter().string(from: .now)
        items = items.map { item in
            var copy = item
            if ids.contains(item.id), copy.readAt == nil { copy.readAt = stamp }
            return copy
        }
        unreadCount = items.filter(\.isUnread).count
    }
}
