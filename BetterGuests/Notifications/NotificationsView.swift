import BetterGuestsUI
import SwiftUI

struct NotificationsView: View {
    let api: MemberAPI
    let open: (TripNotification) -> Void

    @Environment(NotificationsModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BGSpace.control) {
                BGTopBar("Notifications", isHeading: true, onBack: { dismiss() })
                content
            }
            .foregroundStyle(BGColor.ink)
            .padding(16)
        }
        .background(BGColor.ground)
        .toolbar(.hidden, for: .tabBar)
        .refreshable { await model.refresh(api: api) }
        .task { await model.refresh(api: api) }
    }

    @ViewBuilder
    private var content: some View {
        if !model.hasLoaded && !model.loadFailed {
            ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
        } else if model.loadFailed {
            EmptyPanel(
                image: "camp-lantern.webp",
                title: "Notifications didn’t load",
                message: "Check your connection.",
                actionLabel: "Try again"
            ) { Task { await model.refresh(api: api) } }
        } else if model.items.isEmpty {
            EmptyPanel(image: "guests.png", title: "You’re all caught up", message: "New updates about your stays show up here.")
        } else {
            if model.unreadCount > 0 {
                BGButton("Mark all as read", variant: .secondary, size: .sm) {
                    Task { await model.markAllRead(api: api) }
                }
            }
            VStack(spacing: 0) {
                ForEach(model.items) { item in
                    row(item)
                }
            }
        }
    }

    private func row(_ item: TripNotification) -> some View {
        Button {
            Task { await model.markRead(item, api: api) }
            open(item)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Circle()
                    .fill(item.isUnread ? BGColor.ink : .clear)
                    .frame(width: 8, height: 8)
                    .padding(.top, 7)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .font(BGFont.sans(16, weight: item.isUnread ? .semibold : .regular))
                        .multilineTextAlignment(.leading)
                    if let body = item.body, !body.isEmpty {
                        Text(body).font(BGFont.sans(14)).foregroundStyle(BGColor.ink2).multilineTextAlignment(.leading)
                    }
                    if let when = Self.ago(item.createdAt) {
                        Text(when).font(BGFont.sans(13)).foregroundStyle(BGColor.ink2)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { BGColor.hairline.frame(height: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(item.isUnread ? "Unread. \(item.title)" : item.title))
    }

    static func ago(_ iso: String?) -> String? {
        guard let iso, let date = Dates.instant(iso) else { return nil }
        return date.formatted(.relative(presentation: .named, unitsStyle: .wide))
    }
}

struct NotificationBanner: View {
    let notification: TripNotification
    let open: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(notification.title).font(BGFont.sans(15, weight: .semibold)).multilineTextAlignment(.leading)
                    if let body = notification.body, !body.isEmpty {
                        Text(body).font(BGFont.sans(13)).foregroundStyle(BGColor.ink2).lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button(action: dismiss) {
                Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).frame(width: 44, height: 44)
            }
            .accessibilityLabel(Text("Dismiss"))
        }
        .foregroundStyle(BGColor.ink)
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .background(BGColor.card, in: RoundedRectangle(cornerRadius: BGRadius.input, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: BGRadius.input, style: .continuous).strokeBorder(BGColor.hairline, lineWidth: 1) }
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        .padding(.horizontal, 12)
        .accessibilityElement(children: .contain)
        .onAppear { AccessibilityNotification.Announcement(notification.title).post() }
        .task(id: notification.id) {
            try? await Task.sleep(for: .seconds(6))
            dismiss()
        }
    }
}
