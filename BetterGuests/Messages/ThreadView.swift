import BetterGuestsUI
import SwiftUI

struct ThreadView: View {
    let conversation: Conversation
    let api: MemberAPI
    let viewStay: (String) -> Void

    @State private var page = Loadable<MessagePage>.loading
    @State private var draft = LaunchOptions.string("draft") ?? ""
    @State private var stub: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            header
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { composer }
        .background(BGColor.ground)
        .toolbar(.hidden, for: .navigationBar)
        .stubNotice($stub)
        .task { await load() }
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
            VStack(spacing: 2) {
                BGAvatar(name: conversation.counterpartyName, url: conversation.avatarURL, size: .sm)
                Text(conversation.counterpartyName).font(BGFont.sans(15, weight: .semibold))
                Text(conversation.stayLine).font(BGFont.sans(12)).foregroundStyle(BGColor.ink2)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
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
        .padding(.vertical, 6)
        .overlay(alignment: .bottom) { BGColor.hairline.frame(height: 1) }
    }

    @ViewBuilder
    private var content: some View {
        switch page {
        case .loading:
            BGSkeleton(width: 220, height: 48, radius: 18).padding(24)
        case .failed:
            StateMessage(title: "We could not load this conversation", message: "Check your connection and try again.", actionLabel: "Try again") {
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
                ForEach(Array(page.messages.enumerated()), id: \.element.id) { index, message in
                    if index == 0 || !Dates.sameDay(page.messages[index - 1].createdAt, message.createdAt) {
                        Text(Dates.dayLabel(message.createdAt))
                            .font(BGFont.sans(12))
                            .foregroundStyle(BGColor.ink2)
                            .padding(.top, 12)
                            .padding(.bottom, 4)
                    }
                    if message.isSystem {
                        update(message)
                    } else {
                        line(message, endsRun: endsRun(page.messages, index))
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .defaultScrollAnchor(.bottom)
        .scrollDismissesKeyboard(.interactively)
    }

    private func endsRun(_ messages: [ChatMessage], _ index: Int) -> Bool {
        guard index + 1 < messages.count else { return true }
        let next = messages[index + 1]
        return next.senderRole != messages[index].senderRole
            || !Dates.sameDay(messages[index].createdAt, next.createdAt)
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

    private func line(_ message: ChatMessage, endsRun: Bool) -> some View {
        let mine = message.senderRole == conversation.role
        return HStack(alignment: .bottom, spacing: 8) {
            if mine {
                Spacer(minLength: 56)
            } else {
                Group {
                    if endsRun {
                        BGAvatar(name: conversation.counterpartyName, url: conversation.avatarURL, size: .sm)
                            .scaleEffect(36 / 44)
                    }
                }
                .frame(width: 36, height: 36)
                .accessibilityHidden(true)
            }
            VStack(alignment: mine ? .trailing : .leading, spacing: 3) {
                if let reply = message.replyTo {
                    Text(reply.body.isEmpty ? "Message deleted" : reply.body)
                        .font(BGFont.sans(13))
                        .foregroundStyle(BGColor.ink2)
                        .lineLimit(2)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(BGColor.sunken, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                bubble(message, mine: mine, tail: endsRun)
                if !message.reactionCounts.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(message.reactionCounts, id: \.emoji) { group in
                            Text(group.count > 1 ? "\(group.emoji) \(group.count)" : group.emoji)
                                .font(BGFont.sans(13))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(BGColor.card, in: Capsule())
                                .overlay { Capsule().strokeBorder(BGColor.hairline, lineWidth: 1) }
                        }
                    }
                }
            }
            if !mine { Spacer(minLength: 56) }
        }
    }

    private func bubble(_ message: ChatMessage, mine: Bool, tail: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(message.shownText)
                .font(BGFont.sans(15))
                .textSelection(.enabled)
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
            in: UnevenRoundedRectangle(
                topLeadingRadius: 18,
                bottomLeadingRadius: !mine && tail ? 6 : 18,
                bottomTrailingRadius: mine && tail ? 6 : 18,
                topTrailingRadius: 18,
                style: .continuous
            )
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(mine ? "You" : conversation.counterpartyName): \(message.shownText)"))
    }

    private var composer: some View {
        let canSend = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(alignment: .bottom, spacing: 8) {
            TextField("Write a message", text: $draft, axis: .vertical)
                .font(BGFont.sans(16))
                .foregroundStyle(BGColor.ink)
                .lineLimit(1...5)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .frame(minHeight: 44)
                .background(BGColor.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(BGColor.hairline, lineWidth: 1) }
                .accessibilityLabel(Text("Message to \(conversation.counterpartyName)"))
            Button {
                stub = "Sending is not connected. Your message was not sent."
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(BGColor.onPrimary)
                    .frame(width: 44, height: 44)
                    .background(BGColor.primary, in: Circle())
            }
            .buttonStyle(BGPressStyle())
            .disabled(!canSend)
            .opacity(canSend ? 1 : 0.35)
            .accessibilityLabel(Text("Send"))
        }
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
