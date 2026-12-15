import BetterGuestsUI
import PhotosUI
import SwiftUI
import UIKit

struct ThreadView: View {
    let conversation: Conversation
    let api: MemberAPI
    let cover: URL?
    let openStay: () -> Void
    let openPerson: () -> Void
    let viewStay: (String) -> Void

    @State private var loaded: ThreadModel?
    @State private var draft = ""
    @State private var sentCount = 0
    @State private var stub: String?
    @State private var reporting = false
    @State private var showsPeople = LaunchOptions.flag("peopleopen")
    @State private var removals = MessageRemovals()
    @State private var isAtEnd = true
    @State private var showsReconnecting = false
    @State private var notice: String?
    @State private var deletingHere: Set<String> = []
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var isPreparingPhoto = false
    @FocusState private var isWriting: Bool
    @Environment(RealtimeClient.self) private var realtime
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let menuCloseTime = 0.3
    private static let endID = "thread-end"
    private static let replyPreviewLength = 120
    private static let reconnectingDelay = Duration.milliseconds(1500)

    private var model: ThreadModel {
        loaded ?? ThreadModel(conversation: conversation, api: api)
    }

    private var page: Loadable<MessagePage> { loaded?.page ?? .loading }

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
        .overlay(alignment: .top) {
            if showsReconnecting { ReconnectingPill() }
        }
        .stubNotice($stub)
        .sheet(isPresented: $reporting) {
            ReportSheet(
                subject: .conversation(id: conversation.id, target: conversation.role == "guest" ? .host : .guest),
                api: api,
                close: { reporting = false }
            )
        }
        .task { await run() }
        .task(id: realtime.isConnected) { await watchConnection() }
        .onDisappear { loaded?.leave() }
        .onChange(of: draft) {
            if draft.count > ThreadLog.maximumBody { draft = String(draft.prefix(ThreadLog.maximumBody)) }
            MessageDrafts.write(draft, for: conversation.id)
            loaded?.draftChanged(draft)
        }
        .onChange(of: loaded?.handedBack) {
            if let body = loaded?.handedBack, draft.isEmpty { draft = body }
        }
        .onChange(of: loaded?.isMissing == true) {
            if loaded?.isMissing == true { dismiss() }
        }
        .onChange(of: scenePhase) {
            if scenePhase == .background && draft.isEmpty { loaded?.leave() }
        }
    }

    private func run() async {
        let thread = loaded ?? ThreadModel(conversation: conversation, api: api) { [realtime] in realtime.send($0) }
        if loaded == nil {
            loaded = thread
            draft = LaunchOptions.string("draft") ?? MessageDrafts.read(conversation.id)
        }
        let events = realtime.events(api)
        thread.announce(here: true)
        if case .ready = thread.page { await thread.catchUp() } else { await thread.load() }
        await playLaunchOptions(thread)
        for await event in events {
            if case .messageDeleted(conversation.id, let messageID) = event {
                Task { await vanishDeleted(messageID) }
            } else {
                await thread.handle(event)
            }
        }
    }

    private func watchConnection() async {
        if realtime.isConnected {
            showsReconnecting = false
            return
        }
        try? await Task.sleep(for: Self.reconnectingDelay)
        guard !Task.isCancelled, case .ready = page else { return }
        showsReconnecting = true
    }

    private func vanishDeleted(_ messageID: String) async {
        guard !deletingHere.contains(messageID),
              let target = model.messages.first(where: { $0.id == messageID }) else { return }
        await vanish(target, leavesNote: !model.isMine(target), audible: false)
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
                openPerson: openPerson
            )
            .frame(maxWidth: .infinity)
            Menu {
                Button(conversation.role == "guest" ? "Report this host" : "Report this guest", systemImage: "flag") {
                    reporting = true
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
            EmptyPanel(image: "camp-lantern.webp", title: "Conversation didn’t load", message: "Check your connection.", actionLabel: "Try again") {
                Task { await loaded?.load() }
            }
        case .ready(let page) where page.messages.isEmpty && loaded?.theyAreTyping != true:
            EmptyPanel(image: "chat-bubble.webp", title: "No messages yet")
        case .ready(let page):
            thread(page)
        }
    }

    private func thread(_ page: MessagePage) -> some View {
        ScrollViewReader { proxy in
            threadScroll(page, proxy: proxy)
                .onChange(of: loaded?.ownSends) { scrollToEnd(proxy) }
                .onChange(of: loaded?.arrivals) {
                    if isAtEnd { scrollToEnd(proxy) }
                }
                .onChange(of: loaded?.theyAreTyping) {
                    if isAtEnd { scrollToEnd(proxy) }
                }
                .overlay(alignment: .bottom) {
                    if let notice { NoticePill(text: notice) }
                }
        }
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy) {
        Task {
            withAnimation(reduceMotion ? nil : BGMotion.card) { proxy.scrollTo(Self.endID, anchor: .bottom) }
        }
    }

    private func jump(to messageID: String, proxy: ScrollViewProxy) {
        if model.messages.contains(where: { $0.id == messageID }) {
            withAnimation(reduceMotion ? nil : BGMotion.card) { proxy.scrollTo(messageID, anchor: .center) }
            return
        }
        notice = "Load earlier messages to see it."
        Task {
            try? await Task.sleep(for: .seconds(4))
            notice = nil
        }
    }

    private func threadScroll(_ page: MessagePage, proxy: ScrollViewProxy) -> some View {
        ScrollView {
            LazyVStack(spacing: 6) {
                if let pace = conversation.replyPace {
                    Text("\(conversation.counterpartyName) usually replies \(pace)")
                        .font(BGFont.sans(12))
                        .foregroundStyle(BGColor.ink2)
                }
                if page.hasMore {
                    BGButton("Load earlier messages", variant: .ghost, size: .sm, isLoading: loaded?.isLoadingEarlier == true) {
                        Task {
                            guard let anchor = await loaded?.loadEarlier() else { return }
                            proxy.scrollTo(anchor, anchor: .top)
                        }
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
                            line(message, endsRun: runEnds.contains(message.id), departure: departure, proxy: proxy)
                        }
                    }
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { height in
                        if removals.departures[message.id] == nil { removals.rowHeights[message.id] = height }
                    }
                    .collapsing(to: departure?.rowHeight)
                    .transition(.scale(scale: 0.86, anchor: .bottomTrailing).combined(with: .opacity))
                    .id(message.id)
                }
                if loaded?.theyAreTyping == true {
                    TypingRow(name: conversation.counterpartyName, avatar: conversation.avatarURL)
                }
                Color.clear
                    .frame(height: 1)
                    .id(Self.endID)
                    .onAppear { isAtEnd = true }
                    .onDisappear { isAtEnd = false }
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
            if let booking = message.bookingId {
                BGButton("View stay", variant: .link, size: .sm) { viewStay(booking) }
            }
            Text(Dates.clock(message.createdAt)).font(BGFont.sans(11))
        }
        .foregroundStyle(BGColor.ink2)
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
    }

    private func line(_ message: ChatMessage, endsRun: Bool, departure: Departure?, proxy: ScrollViewProxy) -> some View {
        let mine = model.isMine(message)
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
                    Button {
                        if let id = reply.id { jump(to: id, proxy: proxy) }
                    } label: {
                        quote(reply)
                    }
                    .buttonStyle(BGPressStyle())
                    .disabled(reply.body.isEmpty)
                    .clearedAway(departure)
                }
                bubble(message, mine: mine, tail: endsRun)
                    .contentShape(.contextMenuPreview, bubbleShape(mine: mine, tail: endsRun))
                    .contextMenu { if departure == nil { actions(for: message) } }
                    .modifier(VanishingBubble(departure: departure))
                    .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) {
                        removals.bubbleFrames[message.id] = $0
                    }
                if message.delivery == .failed {
                    unsent(message)
                }
                if !(message.reactions ?? []).isEmpty {
                    reactionRow(message).clearedAway(departure)
                }
            }
            if !mine { Spacer(minLength: 56) }
        }
    }

    private func bubble(_ message: ChatMessage, mine: Bool, tail: Bool) -> some View {
        VStack(alignment: mine ? .trailing : .leading, spacing: 4) {
            if message.hasPhoto { photo(message) }
            if message.hasPhoto && message.shownText.isEmpty {
                stamp(message)
                    .foregroundStyle(BGColor.ink2)
                    .padding(.horizontal, 4)
            } else {
                textBubble(message, mine: mine, tail: tail)
            }
        }
        .opacity(message.delivery == .failed ? 0.8 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(mine ? "You" : conversation.counterpartyName): \(message.hasPhoto ? "Photo. " : "")\(message.shownText)"))
    }

    private func textBubble(_ message: ChatMessage, mine: Bool, tail: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if !message.shownText.isEmpty {
                Text(message.shownText)
                    .font(BGFont.sans(15))
            }
            stamp(message)
                .opacity(mine ? 0.85 : 0.65)
        }
        .foregroundStyle(mine ? BGColor.bubbleSentInk : BGColor.ink)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            mine ? BGColor.bubbleSent : BGColor.bubbleReceived,
            in: bubbleShape(mine: mine, tail: tail)
        )
    }

    private func stamp(_ message: ChatMessage) -> some View {
        Group {
            if message.automatic == true {
                Text(message.private == true ? "Automatic · Private stay details" : "Automatic")
            }
            switch message.delivery {
            case .sending: Text("Sending")
            case .failed: EmptyView()
            case nil: Text(Dates.clock(message.createdAt))
            }
        }
        .font(BGFont.sans(11))
    }

    @ViewBuilder
    private func photo(_ message: ChatMessage) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        Group {
            if let data = message.localPhoto, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else if let url = message.photoURL {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else if phase.error != nil {
                        Image(systemName: "photo")
                            .font(.system(size: 28, weight: .light))
                            .foregroundStyle(BGColor.ink3)
                    } else {
                        ProgressView()
                    }
                }
            }
        }
        .frame(width: 220, height: 220)
        .background(BGColor.sunken)
        .clipShape(shape)
        .accessibilityHidden(true)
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

    private func unsent(_ message: ChatMessage) -> some View {
        Button { loaded?.retry(message.id) } label: {
            Label("Not sent. Tap to try again", systemImage: "exclamationmark.triangle")
                .font(BGFont.sans(13))
                .foregroundStyle(BGColor.error)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(BGPressStyle())
    }

    @ViewBuilder
    private func actions(for message: ChatMessage) -> some View {
        if message.delivery == nil {
            ControlGroup {
                ForEach(ThreadLog.reactionChoices, id: \.self) { emoji in
                    Button(emoji) { Task { await loaded?.react(message, with: emoji) } }
                        .accessibilityLabel(Text("React with \(emoji)"))
                }
            }
            .controlGroupStyle(.palette)
            Button("Reply", systemImage: "bubble.left") {
                loaded?.replyingTo = message
                isWriting = true
            }
        } else if message.delivery == .failed {
            Button("Try again", systemImage: "arrow.clockwise") { loaded?.retry(message.id) }
        }
        Button("Copy text", systemImage: "doc.on.doc") { UIPasteboard.general.string = message.shownText }
        if model.isMine(message) {
            Button(role: .destructive) {
                Task { await remove(message) }
            } label: {
                Label { Text("Delete") } icon: { Image.destructiveTrash }
            }
        }
    }

    private func author(_ message: ChatMessage) -> String {
        model.isMine(message) ? "You" : conversation.counterpartyName
    }

    private func remove(_ message: ChatMessage) async {
        if message.delivery != nil {
            loaded?.discard(message.id)
            await vanish(message, leavesNote: false, audible: true)
            return
        }
        deletingHere.insert(message.id)
        defer { deletingHere.remove(message.id) }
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
        guard case .ready(let shown) = page, removals.departures[message.id] == nil else { return }
        var leaving = removals.leaving
        leaving[message.id] = leavesNote
        await removals.vanish(
            message.id,
            leavesNote: leavesNote,
            audible: audible,
            emptiesDay: !MessageRuns.dayRemains(shown.messages, leaving: leaving, createdAt: message.createdAt),
            look: model.isMine(message)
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
        loaded?.edit(change)
    }

    private func playLaunchOptions(_ thread: ThreadModel) async {
        guard api.client.usesFixtures else { return }
        if let id = LaunchOptions.string("replyto") {
            thread.replyingTo = thread.messages.first { $0.id == id }
        }
        if LaunchOptions.flag("typing") { thread.showSampleTyping() }
        if let body = LaunchOptions.string("send") { thread.send(body) }
        if let id = LaunchOptions.string("remotedelete") {
            try? await Task.sleep(for: .seconds(3))
            await vanishDeleted(id)
        }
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
        let groups = ThreadLog.groups(message.reactions ?? [], viewer: conversation.role)
        let chips = HStack(spacing: 4) {
            ForEach(groups) { group in
                Button { Task { await loaded?.react(message, with: group.emoji) } } label: {
                    Text(group.count > 1 ? "\(group.emoji) \(group.count)" : group.emoji)
                        .font(BGFont.sans(13, weight: group.count > 1 ? .semibold : .regular))
                        .foregroundStyle(group.isMine ? BGColor.sandInk : BGColor.ink)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 8)
                        .frame(minHeight: 28)
                        .background(group.isMine ? BGColor.sand : BGColor.card, in: Capsule())
                        .overlay { Capsule().strokeBorder(BGColor.hairline, lineWidth: 1) }
                        .contentShape(Rectangle().inset(by: -6))
                }
                .buttonStyle(BGPressStyle())
                .accessibilityLabel(Text("\(group.emoji) \(group.count)\(group.isMine ? ", including you" : "")"))
                .accessibilityAddTraits(group.isMine ? .isSelected : [])
            }
        }
        return ViewThatFits(in: .horizontal) {
            chips
            ScrollView(.horizontal) { chips }
                .scrollIndicators(.hidden)
        }
    }

    private var composer: some View {
        VStack(spacing: 8) {
            if let target = loaded?.replyingTo { replyBar(target) }
            entry
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(BGColor.ground)
    }

    private func replyBar(_ target: ChatMessage) -> some View {
        let mine = model.isMine(target)
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Replying to \(mine ? "yourself" : conversation.counterpartyName)")
                    .font(BGFont.sans(13, weight: .semibold))
                Text(target.body.prefix(Self.replyPreviewLength))
                    .font(BGFont.sans(13))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { loaded?.replyingTo = nil } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(BGPressStyle())
            .accessibilityLabel(Text("Cancel reply"))
        }
        .foregroundStyle(mine ? BGColor.bubbleSentInk : BGColor.ink2)
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .background(
            mine ? BGColor.bubbleSent : BGColor.sunken,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
    }

    private var entry: some View {
        let canSend = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(alignment: .bottom, spacing: 4) {
            PhotosPicker(selection: $pickedPhoto, matching: .images) {
                Image(systemName: isPreparingPhoto ? "hourglass" : "photo")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(BGColor.ink2)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(BGPressStyle())
            .disabled(isPreparingPhoto || loaded == nil)
            .padding(.leading, 4)
            .accessibilityLabel(Text("Send a photo"))
            .onChange(of: pickedPhoto) { Task { await sendPicked() } }
            TextField("Write a message", text: $draft, axis: .vertical)
                .focused($isWriting)
                .font(BGFont.sans(16))
                .foregroundStyle(BGColor.ink)
                .lineLimit(1...5)
                .padding(.leading, 4)
                .padding(.vertical, 11)
                .frame(minHeight: 44)
                .accessibilityLabel(Text("Message to \(conversation.counterpartyName)"))
            Button {
                if loaded?.send(draft) != nil {
                    draft = ""
                    sentCount += 1
                }
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(BGColor.onPrimary)
                    .frame(width: 36, height: 36)
                    .modifier(GlassSendSurface())
                    .contentShape(Circle().inset(by: -4))
            }
            .buttonStyle(BGPressStyle())
            .sensoryFeedback(.impact(weight: .medium), trigger: sentCount)
            .disabled(!canSend)
            .opacity(canSend ? 1 : 0.35)
            .padding(4)
            .accessibilityLabel(Text("Send"))
        }
        .background(BGColor.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(BGColor.hairline, lineWidth: 1) }
    }

    private func sendPicked() async {
        guard let item = pickedPhoto else { return }
        pickedPhoto = nil
        isPreparingPhoto = true
        defer { isPreparingPhoto = false }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data),
              let jpeg = ChatPhoto.jpeg(from: image) else {
            BGErrorToast.show("That photo could not be read. Pick another.")
            return
        }
        if loaded?.sendPhoto(jpeg) != nil { sentCount += 1 }
    }
}

private struct TypingRow: View {
    let name: String
    let avatar: URL?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            BGAvatar(name: name, url: avatar, size: .sm)
                .scaleEffect(36 / 44)
                .frame(width: 36, height: 36)
            TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
                HStack(spacing: 5) {
                    ForEach(0..<3, id: \.self) { index in
                        let phase = sin(timeline.date.timeIntervalSinceReferenceDate * 5 - Double(index) * 0.9)
                        Circle()
                            .fill(BGColor.ink2)
                            .frame(width: 7, height: 7)
                            .opacity(0.45 + 0.4 * max(0, phase))
                            .offset(y: reduceMotion ? 0 : -3 * max(0, phase))
                    }
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(BGColor.bubbleReceived, in: Capsule())
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(name) is typing"))
        .onAppear { AccessibilityNotification.Announcement("\(name) is typing").post() }
    }
}

private struct ReconnectingPill: View {
    var body: some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small).tint(BGColor.onPrimary)
            Text("Reconnecting").font(BGFont.sans(14, weight: .medium))
        }
        .foregroundStyle(BGColor.onPrimary)
        .padding(.vertical, 10)
        .padding(.leading, 14)
        .padding(.trailing, 18)
        .background(BGColor.primary, in: Capsule())
        .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
    }
}

private struct NoticePill: View {
    let text: String

    var body: some View {
        Text(text)
            .font(BGFont.sans(14))
            .multilineTextAlignment(.center)
            .foregroundStyle(BGColor.ink)
            .padding(.vertical, 10)
            .padding(.horizontal, 16)
            .background(BGColor.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
            .padding(16)
            .onAppear { AccessibilityNotification.Announcement(text).post() }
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
