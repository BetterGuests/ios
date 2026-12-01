import BetterGuestsUI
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

struct CashBackWin: Equatable, Identifiable {
    let id: String
    let bookingID: String
    let amount: String?
    let hostReviewed: Bool

    private static let kinds = ["cashback_paid", "cashback_earned"]

    static func pick(_ items: [TripNotification], shown: Set<String>) -> CashBackWin? {
        let due = items.first {
            $0.readAt == nil && $0.role == "guest" && kinds.contains($0.kind) && !shown.contains($0.id)
        }
        guard let due else { return nil }
        return CashBackWin(
            id: due.id,
            bookingID: due.bookingId,
            amount: due.title.firstMatch(of: /\$[\d,]+(?:\.\d{2})?/).map { String($0.output) },
            hostReviewed: items.contains { $0.kind == "review_published" && $0.bookingId == due.bookingId }
        )
    }
}

extension MemberAPI {
    func notifications() async throws -> [TripNotification] {
        if isSample && !LaunchOptions.flag("celebrate") { return [] }
        let inbox = try await get("api/v1/notifications", fixture: "fixture-notifications", as: NotificationInbox.self)
        return inbox.notifications ?? []
    }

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

struct CashBackCelebrationView: View {
    let win: CashBackWin
    let close: () -> Void
    let readReview: () -> Void

    @State private var fireworks = 0
    @State private var rain = 0
    @AccessibilityFocusState private var isHeadingFocused: Bool

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(red: 21 / 255, green: 18 / 255, blue: 15 / 255)
                .opacity(0.55)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            VStack(spacing: 12) {
                Image(uiImage: .bundled("cash-stack.webp"))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 80, height: 80)
                    .accessibilityHidden(true)
                headline
                    .font(BGFont.sans(34, weight: .medium, relativeTo: .largeTitle))
                    .tracking(-1.5)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($isHeadingFocused)
                Text("Arrives in 5–10 days.")
                    .font(BGFont.sans(15))
                    .foregroundStyle(BGColor.ink2)
                BGButton("Done", fullWidth: true, action: close)
                    .padding(.top, 8)
                if win.hostReviewed {
                    BGButton("Read your review", variant: .ghost, size: .md, action: readReview)
                }
            }
            .foregroundStyle(BGColor.ink)
            .padding(BGSpace.card)
            .frame(maxWidth: 440)
            .background(BGColor.card, in: RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous))
            .padding(12)
        }
        .celebration(.fireworks, trigger: fireworks)
        .celebration(.moneyRain, trigger: rain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
        .task {
            isHeadingFocused = true
            fireworks += 1
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            rain += 1
        }
    }

    private var headline: Text {
        let amount = Text(win.amount.map { "+\($0)" } ?? "Cash").foregroundStyle(BGColor.verifiedInk)
        return Text("\(amount) back.")
    }
}
