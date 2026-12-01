import BetterGuestsUI
import SwiftUI

struct MessagesView: View {
    let api: MemberAPI
    let cover: (String) -> URL?
    let open: (Conversation) -> Void
    let explore: () -> Void

    @State private var conversations = Loadable<[Conversation]>.loading
    @State private var showsHidden = LaunchOptions.flag("hidden")
    @State private var doomed: Conversation?
    @State private var isDeleting = false
    @State private var pinning: Set<String> = []
    @Environment(RealtimeClient.self) private var realtime

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BGSpace.control) {
                PageHeading(title: "Messages")
                content
            }
            .padding(16)
        }
        .solidStatusBar()
        .refreshable { await load() }
        .task { await load() }
        .task { await listen() }
        .fullScreenCover(item: $doomed) { conversation in
            ConfirmDelete(
                title: "Delete this conversation?",
                message: "\(conversation.counterpartyName) keeps their copy. A new message brings it back without the old ones.",
                isBusy: isDeleting,
                onCancel: { if !isDeleting { dismissConfirm() } },
                onConfirm: { Task { await delete(conversation) } }
            )
            .presentationBackground(.clear)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch conversations {
        case .loading:
            ConversationListSkeleton()
        case .failed:
            EmptyPanel(image: "camp-lantern.webp", title: "Messages didn’t load", message: "Check your connection.", actionLabel: "Try again") {
                Task { await load() }
            }
        case .ready(let all) where all.isEmpty:
            EmptyPanel(
                image: "guests.png",
                title: "No messages yet",
                actionLabel: "Find a stay",
                action: explore
            )
        case .ready(let all):
            list(all)
        }
    }

    private func list(_ all: [Conversation]) -> some View {
        let shown = all.filter(\.pinned) + all.filter { !$0.pinned && !$0.stayEnded }
        let hidden = all.filter { !$0.pinned && $0.stayEnded }
        return VStack(alignment: .leading, spacing: 10) {
            ForEach(shown) { row($0) }
            if !hidden.isEmpty {
                hiddenToggle(count: hidden.count)
                if showsHidden {
                    ForEach(hidden) { row($0) }
                }
            }
        }
    }

    private func hiddenToggle(count: Int) -> some View {
        Button { showsHidden.toggle() } label: {
            HStack(spacing: 12) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .rotationEffect(.degrees(showsHidden ? 90 : 0))
                    .frame(width: 20)
                Text("Hidden · \(count)").font(BGFont.sans(15, weight: .medium))
                Spacer(minLength: 0)
            }
            .foregroundStyle(BGColor.ink)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(BGPressStyle())
        .accessibilityValue(showsHidden ? Text("Expanded") : Text("Collapsed"))
    }

    private func row(_ conversation: Conversation) -> some View {
        let unread = conversation.unreadCount > 0
        return Button { open(conversation) } label: {
            HStack(spacing: 14) {
                face(conversation)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        if conversation.pinned {
                            Image(systemName: "pin").font(.system(size: 12)).accessibilityLabel(Text("Pinned"))
                        }
                        Text(conversation.counterpartyName).font(BGFont.sans(16, weight: .semibold))
                        Spacer(minLength: 8)
                        Text(Dates.shortAge(conversation.lastMessageAt))
                            .font(BGFont.sans(13, weight: unread ? .semibold : .regular))
                            .foregroundStyle(unread ? BGColor.ink : BGColor.ink2)
                    }
                    Group {
                        Text(conversation.listingTitle)
                        Text(conversation.stayLine)
                    }
                    .font(BGFont.sans(13))
                    .foregroundStyle(BGColor.ink2)
                    HStack(spacing: 8) {
                        Text(preview(conversation))
                            .font(BGFont.sans(15, weight: unread ? .semibold : .regular))
                            .foregroundStyle(unread ? BGColor.ink : BGColor.ink2)
                        Spacer(minLength: 0)
                        if unread { badge(conversation.unreadCount) }
                    }
                }
                .foregroundStyle(BGColor.ink)
                .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(BGColor.card, in: RoundedRectangle(cornerRadius: BGRadius.chip, style: .continuous))
            .shadow(color: .black.opacity(0.06), radius: 1, y: 1)
        }
        .buttonStyle(BGPressStyle())
        .accessibilityElement(children: .combine)
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: BGRadius.chip, style: .continuous))
        .contextMenu { actions(for: conversation) }
        .transition(.opacity)
    }

    @ViewBuilder
    private func actions(for conversation: Conversation) -> some View {
        Button(conversation.pinned ? "Unpin" : "Pin to top", systemImage: "pin") {
            Task { await togglePin(conversation) }
        }
        Button(role: .destructive) {
            withoutAnimation { doomed = conversation }
        } label: {
            Label {
                Text("Delete")
            } icon: {
                if conversation.canDelete == true {
                    Image.destructiveTrash
                } else {
                    Image(systemName: "trash")
                }
            }
            if conversation.canDelete != true { Text("After the stay is over") }
        }
        .disabled(conversation.canDelete != true)
    }

    private func delete(_ conversation: Conversation) async {
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await api.deleteConversation(id: conversation.id)
        } catch let error as APIError where error.status == 409 && error.serverMessage != nil {
            BGErrorToast.show(APIError.reason(for: error))
            return
        } catch {
            BGErrorToast.show("That conversation was not deleted. Try again.")
            return
        }
        dismissConfirm()
        if case .ready(let all) = conversations {
            withAnimation(.timingCurve(0.37, 0, 0.23, 1, duration: 0.22)) {
                conversations = .ready(all.filter { $0.id != conversation.id })
            }
        }
    }

    private func dismissConfirm() {
        withoutAnimation { doomed = nil }
    }

    private func withoutAnimation(_ change: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }

    private func preview(_ conversation: Conversation) -> String {
        let last = conversation.lastMessagePreview ?? ""
        return last.isEmpty ? "No messages yet" : last
    }

    private func badge(_ count: Int) -> some View {
        Text("\(count)")
            .font(BGFont.sans(12, weight: .semibold))
            .foregroundStyle(BGColor.bubbleSentInk)
            .padding(.horizontal, 6)
            .frame(minWidth: 22, minHeight: 22)
            .background(BGColor.bubbleSent, in: Capsule())
            .accessibilityLabel(Text("\(count) unread"))
    }

    @ViewBuilder
    private func face(_ conversation: Conversation) -> some View {
        if let url = cover(conversation.listingId) {
            ZStack(alignment: .topLeading) {
                CoverThumb(url: url, side: 52)
                BGAvatar(name: conversation.counterpartyName, url: conversation.avatarURL, size: .sm)
                    .scaleEffect(30 / 44)
                    .frame(width: 30, height: 30)
                    .overlay { Circle().strokeBorder(BGColor.card, lineWidth: 2).padding(-2) }
                    .offset(x: 30, y: 30)
            }
            .frame(width: 60, height: 60, alignment: .topLeading)
            .accessibilityHidden(true)
        } else {
            BGAvatar(name: conversation.counterpartyName, url: conversation.avatarURL)
        }
    }

    private func listen() async {
        for await event in realtime.events(api) where event.changesInbox {
            await load()
        }
    }

    private func load() async {
        do {
            conversations = .ready(try await api.conversations())
        } catch is CancellationError {
        } catch {
            if case .ready = conversations { return }
            conversations = .failed
        }
    }

    private func togglePin(_ conversation: Conversation) async {
        guard !pinning.contains(conversation.id) else { return }
        pinning.insert(conversation.id)
        defer { pinning.remove(conversation.id) }
        let pinned = !conversation.pinned
        setPinned(pinned, id: conversation.id)
        do {
            try await api.setPinned(pinned, conversationID: conversation.id)
            if !api.isSample { await load() }
        } catch {
            setPinned(!pinned, id: conversation.id)
            BGErrorToast.show(pinned ? "That conversation was not pinned. Try again." : "That conversation was not unpinned. Try again.")
        }
    }

    private func setPinned(_ pinned: Bool, id: String) {
        guard case .ready(var all) = conversations else { return }
        for index in all.indices where all[index].id == id { all[index].pinned = pinned }
        withAnimation(BGMotion.card) { conversations = .ready(all) }
    }
}
