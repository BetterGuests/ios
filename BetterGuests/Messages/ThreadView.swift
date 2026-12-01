import BetterGuestsUI
import SwiftUI
import UIKit

struct ThreadView: View {
    let conversation: Conversation
    let api: MemberAPI
    let cover: URL?
    let openStay: () -> Void
    let viewStay: (String) -> Void

    @State private var page = Loadable<MessagePage>.loading
    @State private var draft = LaunchOptions.string("draft") ?? ""
    @State private var stub: String?
    @State private var showsPeople = LaunchOptions.flag("peopleopen")
    @State private var removals = MessageRemovals()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let menuCloseTime = 0.3
    private static let reactionChoices = ["👍", "❤️", "😂", "😮", "😢", "🙏"]

    var body: some View {
        VStack(spacing: 0) {
            header
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .simultaneousGesture(TapGesture().onEnded { showsPeople = false })
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { composer }
        .background(BGColor.ground)
        .toolbar(.hidden, for: .navigationBar)
        .overlay { SandLayer(bursts: removals.bursts) }
        .stubNotice($stub)
        .task {
            await load()
            await playRemoteDeletion()
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .medium))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(BGPressStyle())
            .accessibilityLabel(Text("Back to messages"))
            ConversationPeople(
                conversation: conversation,
                cover: cover,
                isOpen: $showsPeople,
                openStay: openStay,
                openPerson: { stub = "Viewing another person's profile is not in the app yet." }
            )
            .frame(maxWidth: .infinity)
            Menu {
                Button(conversation.role == "guest" ? "Report this host" : "Report this guest", systemImage: "flag") {
                    stub = "Reporting is not connected. Nothing was sent."
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18, weight: .medium))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text("More options"))
        }
        .foregroundStyle(BGColor.ink)
        .padding(.horizontal, 8)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .background {
            BGColor.ground.onTapGesture { showsPeople = false }
        }
        .overlay(alignment: .bottom) { BGColor.hairline.frame(height: 1) }
    }

    @ViewBuilder
    private var content: some View {
        switch page {
        case .loading:
            ThreadSkeleton()
        case .failed:
            EmptyPanel(image: "camp-lantern.webp", title: "We could not load this conversation", message: "Check your connection and try again.", actionLabel: "Try again") {
                Task { await load() }
            }
        case .ready(let page) where page.messages.isEmpty:
            EmptyPanel(
                image: "chat-bubble.webp",
                title: "No messages yet",
                message: "Say hello to \(conversation.counterpartyName)."
            )
        case .ready(let page):
            thread(page)
        }
    }

    private func thread(_ page: MessagePage) -> some View {
        ScrollView {
            LazyVStack(spacing: 6) {
                if let pace = conversation.replyPace {
                    Text("\(conversation.counterpartyName) usually replies \(pace)")
                        .font(BGFont.sans(12))
                        .foregroundStyle(BGColor.ink2)
                }
                if page.hasMore {
                    BGButton("Load earlier messages", variant: .ghost, size: .sm) {
                        stub = "Earlier messages are not loaded in the app yet."
                    }
                }
                let runEnds = MessageRuns.runEndIDs(page.messages, leaving: removals.leaving)
                ForEach(Array(page.messages.enumerated()), id: \.element.id) { index, message in
                    let departure = removals.departures[message.id]
                    if index == 0 || !Dates.sameDay(page.messages[index - 1].createdAt, message.createdAt) {
                        Text(Dates.dayLabel(message.createdAt))
                            .font(BGFont.sans(12))
                            .foregroundStyle(BGColor.ink2)
                            .padding(.top, 12)
                            .padding(.bottom, 4)
                            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) {
                                removals.headingHeights[message.id] = $0
                            }
                            .collapsing(to: departure?.headingHeight, fades: departure?.headingIsGone == true)
                    }
                    Group {
                        if message.isRemoved {
                            RemovalNote(author: author(message))
                        } else if message.isSystem {
                            update(message)
                        } else {
                            line(message, endsRun: runEnds.contains(message.id), departure: departure)
                        }
                    }
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { height in
                        if removals.departures[message.id] == nil { removals.rowHeights[message.id] = height }
                    }
                    .collapsing(to: departure?.rowHeight)
                    .transition(.scale(scale: 0.86, anchor: .bottomTrailing).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .defaultScrollAnchor(.bottom)
        .scrollDismissesKeyboard(.interactively)
    }

    private func update(_ message: ChatMessage) -> some View {
        VStack(spacing: 4) {
            Text(message.body).font(BGFont.sans(13)).multilineTextAlignment(.center)
            if let booking = message.bookingId, conversation.role == "guest" {
                BGButton("View stay", variant: .link, size: .sm) { viewStay(booking) }
            }
            Text(Dates.clock(message.createdAt)).font(BGFont.sans(11))
        }
        .foregroundStyle(BGColor.ink2)
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
    }

    private func line(_ message: ChatMessage, endsRun: Bool, departure: Departure?) -> some View {
        let mine = isMine(message)
        return HStack(alignment: .bottom, spacing: 8) {
            if mine {
                Spacer(minLength: 56)
            } else {
                ZStack {
                    Color.clear
                    if endsRun {
                        BGAvatar(name: conversation.counterpartyName, url: conversation.avatarURL, size: .sm)
                            .scaleEffect(36 / 44)
                    }
                }
                .frame(width: 36, height: 36)
                .clearedAway(departure)
                .accessibilityHidden(true)
            }
            VStack(alignment: mine ? .trailing : .leading, spacing: 3) {
                if let reply = message.replyTo {
                    quote(reply).clearedAway(departure)
                }
                bubble(message, mine: mine, tail: endsRun)
                    .contentShape(.contextMenuPreview, bubbleShape(mine: mine, tail: endsRun))
                    .contextMenu { if departure == nil { actions(for: message) } }
                    .modifier(VanishingBubble(departure: departure))
                    .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) {
                        removals.bubbleFrames[message.id] = $0
                    }
                if !message.reactionCounts.isEmpty {
                    reactionRow(message).clearedAway(departure)
                }
            }
            if !mine { Spacer(minLength: 56) }
        }
    }

    private func bubble(_ message: ChatMessage, mine: Bool, tail: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(message.shownText)
                .font(BGFont.sans(15))
            Group {
                if message.automatic == true {
                    Text(message.private == true ? "Automatic · Private stay details" : "Automatic")
                }
                Text(Dates.clock(message.createdAt))
            }
            .font(BGFont.sans(11))
            .opacity(mine ? 0.85 : 0.65)
        }
        .foregroundStyle(mine ? BGColor.bubbleSentInk : BGColor.ink)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            mine ? BGColor.bubbleSent : BGColor.bubbleReceived,
            in: bubbleShape(mine: mine, tail: tail)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(mine ? "You" : conversation.counterpartyName): \(message.shownText)"))
    }

    private func bubbleShape(mine: Bool, tail: Bool) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 18,
            bottomLeadingRadius: !mine && tail ? 6 : 18,
            bottomTrailingRadius: mine && tail ? 6 : 18,
            topTrailingRadius: 18,
            style: .continuous
        )
    }

    @ViewBuilder
    private func actions(for message: ChatMessage) -> some View {
        ControlGroup {
            ForEach(Self.reactionChoices, id: \.self) { emoji in
                Button(emoji) { stub = "Reactions are not connected yet." }
                    .accessibilityLabel(Text("React with \(emoji)"))
            }
        }
        .controlGroupStyle(.palette)
        Button("Reply", systemImage: "bubble.left") { stub = "Replying is not connected yet." }
        Button("Copy text", systemImage: "doc.on.doc") { UIPasteboard.general.string = message.shownText }
        if isMine(message) {
            Button(role: .destructive) {
                Task { await remove(message) }
            } label: {
                Label { Text("Delete") } icon: { Image.destructiveTrash }
            }
        }
    }

    private func isMine(_ message: ChatMessage) -> Bool {
        message.senderRole == conversation.role
    }

    private func author(_ message: ChatMessage) -> String {
        isMine(message) ? "You" : conversation.counterpartyName
    }

    private func remove(_ message: ChatMessage) async {
        let conversationID = conversation.id
        let request = Task { () -> Bool in
            do {
                try await api.deleteMessage(conversationID: conversationID, messageID: message.id)
                return true
            } catch {
                return false
            }
        }
        try? await Task.sleep(for: .seconds(Self.menuCloseTime))
        await vanish(message, leavesNote: false, audible: true)
        if await request.value { return }
        withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.3)) { restore(message) }
        BGErrorToast.show("That message was not deleted. Try again.")
    }

    private func vanish(_ message: ChatMessage, leavesNote: Bool, audible: Bool) async {
        guard case .ready(let shown) = page else { return }
        var leaving = removals.leaving
        leaving[message.id] = leavesNote
        await removals.vanish(
            message.id,
            leavesNote: leavesNote,
            audible: audible,
            emptiesDay: !MessageRuns.dayRemains(shown.messages, leaving: leaving, createdAt: message.createdAt),
            look: isMine(message)
                ? (BGColor.bubbleSent, BGColor.bubbleSentInk)
                : (BGColor.bubbleReceived, BGColor.ink),
            reduceMotion: reduceMotion,
            onSweep: { blankReplies(to: message.id) }
        )
        edit { messages in
            if leavesNote {
                messages = messages.map { $0.id == message.id ? $0.asRemovalNote : $0 }
            } else {
                messages.removeAll { $0.id == message.id }
            }
        }
        removals.finish(message.id)
    }

    private func blankReplies(to id: String) {
        withAnimation(.timingCurve(0.37, 0, 0.23, 1, duration: SandTiming.sweepTotal)) {
            edit { messages in
                for index in messages.indices where messages[index].replyTo?.id == id {
                    messages[index].replyTo?.body = ""
                }
            }
        }
    }

    private func restore(_ message: ChatMessage) {
        edit { messages in
            messages.removeAll { $0.id == message.id }
            let index = messages.firstIndex { $0.createdAt > message.createdAt } ?? messages.endIndex
            messages.insert(message, at: index)
        }
    }

    private func edit(_ change: (inout [ChatMessage]) -> Void) {
        guard case .ready(var shown) = page else { return }
        change(&shown.messages)
        page = .ready(shown)
    }

    private func playRemoteDeletion() async {
        guard api.client.usesFixtures, let id = LaunchOptions.string("remotedelete") else { return }
        try? await Task.sleep(for: .seconds(3))
        guard case .ready(let shown) = page, let target = shown.messages.first(where: { $0.id == id }) else { return }
        await vanish(target, leavesNote: !isMine(target), audible: false)
    }

    private func quote(_ reply: ChatMessage.Reply) -> some View {
        let isOwn = reply.senderRole == conversation.role
        let isGone = reply.body.isEmpty
        return Text(isGone ? "Message deleted" : reply.body)
            .font(BGFont.sans(13))
            .italic(isGone)
            .foregroundStyle(isOwn ? BGColor.bubbleSentInk : BGColor.ink)
            .lineLimit(isGone ? 1 : 2)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                isOwn ? BGColor.bubbleSent : BGColor.bubbleReceived,
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .opacity(0.45)
    }

    private func reactionRow(_ message: ChatMessage) -> some View {
        let chips = HStack(spacing: 4) {
            ForEach(message.reactionCounts, id: \.emoji) { group in
                Text(group.count > 1 ? "\(group.emoji) \(group.count)" : group.emoji)
                    .font(BGFont.sans(13))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(BGColor.card, in: Capsule())
                    .overlay { Capsule().strokeBorder(BGColor.hairline, lineWidth: 1) }
            }
        }
        return ViewThatFits(in: .horizontal) {
            chips
            ScrollView(.horizontal) { chips }
                .scrollIndicators(.hidden)
        }
    }

    private var composer: some View {
        let canSend = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(alignment: .bottom, spacing: 4) {
            TextField("Write a message", text: $draft, axis: .vertical)
                .font(BGFont.sans(16))
                .foregroundStyle(BGColor.ink)
                .lineLimit(1...5)
                .padding(.leading, 16)
                .padding(.vertical, 11)
                .frame(minHeight: 44)
                .accessibilityLabel(Text("Message to \(conversation.counterpartyName)"))
            Button {
                BGErrorToast.show("Sending is not connected. Your message was not sent.")
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(BGColor.onPrimary)
                    .frame(width: 36, height: 36)
                    .modifier(GlassSendSurface())
                    .contentShape(Circle().inset(by: -4))
            }
            .buttonStyle(BGPressStyle())
            .disabled(!canSend)
            .opacity(canSend ? 1 : 0.35)
            .padding(4)
            .accessibilityLabel(Text("Send"))
        }
        .background(BGColor.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(BGColor.hairline, lineWidth: 1) }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(BGColor.ground)
    }

    private func load() async {
        do {
            page = .ready(try await api.messages(conversationID: conversation.id))
        } catch {
            page = .failed
        }
    }
}

private struct GlassSendSurface: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular.tint(BGColor.primary).interactive(), in: Circle())
        } else {
            content.background(BGColor.primary, in: Circle())
        }
    }
}
