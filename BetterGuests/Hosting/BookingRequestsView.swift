import BetterGuestsUI
import SwiftUI

struct BookingRequestsView: View {
    let api: MemberAPI
    let open: (Booking) -> Void
    let message: (Booking) async -> Bool
    let onAnswered: (Booking) -> Void

    @State private var requests = Loadable<[Booking]>.loading
    @State private var answeredIDs: Set<String> = []
    @State private var skipped: [String] = []
    @State private var busy: (id: String, doing: SwipeRequestCard.Busy)?
    @State private var idLapsed = false
    @State private var notice: String?
    @Environment(\.dismiss) private var dismiss

    static let deckWidth: CGFloat = 420

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BGSpace.control) {
                BGTopBar("Booking requests", isHeading: true, onBack: { dismiss() })
                content
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await load() }
        .task { await load() }
        .solidStatusBar()
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder
    private var content: some View {
        switch requests {
        case .loading:
            BookingRequestsSkeleton()
        case .failed:
            EmptyPanel(image: "camp-lantern.webp", title: "Booking requests did not load", message: "Check your connection and try again.", actionLabel: "Try again") {
                requests = .loading
                Task { await load() }
            }
        case .ready(let all):
            deck(all.filter { !answeredIDs.contains($0.id) })
        }
    }

    @ViewBuilder
    private func deck(_ waiting: [Booking]) -> some View {
        Text(RequestAnswer.lede(waiting: waiting.count))
            .font(BGFont.sans(15))
            .foregroundStyle(BGColor.ink2)
        if let notice { BGBanner(.info, message: notice) }
        if idLapsed { IDLapsedNotice() }
        if let current = RequestAnswer.queue(waiting, skipped: skipped).first {
            SwipeRequestCard(
                request: current,
                api: api,
                busy: busy?.id == current.id ? busy?.doing : nil,
                onApprove: { Task { await decide(current, .approve) } },
                onDeny: { reason in Task { await decide(current, .deny, reason: reason) } },
                onDetails: { open(current) },
                onMessage: { Task { await messageGuest(current) } },
                onSkip: waiting.count > 1 ? { skip(current.id) } : nil
            )
            .id(current.id)
            .frame(maxWidth: Self.deckWidth)
            .frame(maxWidth: .infinity)
        }
    }

    private func skip(_ id: String) {
        skipped = skipped.filter { $0 != id } + [id]
    }

    private func load() async {
        do {
            requests = .ready(try await api.hostRequests())
        } catch is CancellationError {
        } catch {
            if case .ready = requests { return }
            requests = .failed
        }
    }

    private func decide(_ request: Booking, _ verdict: Verdict, reason: String = "") async {
        guard busy == nil else { return }
        busy = (request.id, .answering(verdict))
        idLapsed = false
        notice = nil
        do {
            let answered = try await api.answer(request, verdict, reason: reason)
            notice = RequestAnswer.notice(verdict, guest: request.guest)
            answeredIDs.insert(request.id)
            onAnswered(answered)
        } catch is CancellationError {
        } catch {
            switch RequestAnswer.Refusal(guest: request.guest, error: error) {
            case .needsID: idLapsed = true
            case .message(let text): BGErrorToast.show(text)
            }
        }
        busy = nil
        await load()
    }

    private func messageGuest(_ request: Booking) async {
        guard busy == nil else { return }
        busy = (request.id, .messaging)
        defer { busy = nil }
        if await !message(request) {
            BGErrorToast.show(RequestAnswer.messagesDidNotOpen)
        }
    }
}
