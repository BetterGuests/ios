import BetterGuestsUI
import SwiftUI

struct ReservationView: View {
    private let original: Booking
    private let api: MemberAPI
    private let message: () async -> Bool
    private let onAnswered: (Booking) -> Void

    @State private var latest: Booking?
    @State private var reputation = GuestReputation()
    @State private var cashback: Loadable<HostCashback?> = .loading
    @State private var stay: TripStay?
    @State private var isLoadingStay = true
    @State private var denying = LaunchOptions.flag("denying")
    @State private var reason = ""
    @State private var rejecting: String?
    @State private var note = ""
    @State private var noteError = false
    @State private var answering: Verdict?
    @State private var idLapsed = false
    @State private var notice: String?
    @State private var reviewing: (key: String, decision: PhotoDecision)?
    @State private var reviewed: (label: String, text: String)?
    @State private var isMessaging = false
    @Environment(\.dismiss) private var dismiss

    init(
        booking: Booking,
        api: MemberAPI,
        message: @escaping () async -> Bool,
        onAnswered: @escaping (Booking) -> Void
    ) {
        original = booking
        self.api = api
        self.message = message
        self.onAnswered = onAnswered
    }

    private var booking: Booking { latest ?? original }
    private var isRequest: Bool { booking.status == .requested }
    private var isApprovable: Bool { booking.paymentStatus == "authorized" }
    private var hasPhotos: Bool { [.confirmed, .completed].contains(booking.status) }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: BGSpace.card) {
                    BGTopBar(isRequest ? "Booking request" : booking.guest, isHeading: true, onBack: { dismiss() })
                    if let notice { BGBanner(.info, message: notice) }
                    guest
                    if let summary = reputation.summary, let text = summary.text {
                        GuestSummaryCard(summary: summary, text: text)
                    }
                    stayCard
                    moneyCard
                    if isRequest {
                        decide.id("decide")
                    } else {
                        lapsed
                        messaging
                        photos.id("photos")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await refresh() }
            .task {
                await load()
                guard let anchor = LaunchOptions.string("scroll") else { return }
                try? await Task.sleep(for: .milliseconds(600))
                proxy.scrollTo(anchor, anchor: .bottom)
            }
        }
        .background(BGColor.ground)
        .solidStatusBar()
        .toolbar(.hidden, for: .navigationBar)
        .loadsReputation(bookingID: original.id, api: api, into: $reputation)
    }

    private var guest: some View {
        HStack(spacing: 16) {
            BGAvatar(name: booking.guest, size: isRequest ? .lg : .md)
            VStack(alignment: .leading, spacing: 4) {
                Text(booking.guest).font(BGFont.sans(22, weight: .semibold, relativeTo: .title2))
                if booking.guestVerified == true {
                    Label {
                        Text("Verified guest")
                    } icon: {
                        BGVerifiedStamp(size: 18)
                    }
                        .font(BGFont.sans(14, weight: .medium))
                        .foregroundStyle(BGColor.bubbleSent)
                }
                if !isRequest {
                    Text(booking.status.reservationLabel(paymentStatus: booking.paymentStatus))
                        .font(BGFont.sans(14))
                        .foregroundStyle(BGColor.ink2)
                }
                if let reviews = reputation.reviews {
                    GuestRatingLine(reviews: reviews, guestName: booking.guest)
                }
            }
        }
        .foregroundStyle(BGColor.ink)
    }

    private var stayCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text([booking.listingTitle, booking.place].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(BGFont.sans(16, weight: .medium))
            HStack(alignment: .top, spacing: 16) {
                moment("Check-in", day: booking.startsOn, at: stay?.checkInAt)
                moment("Checkout", day: booking.endsOn, at: stay?.checkOutAt)
            }
        }
        .foregroundStyle(BGColor.ink)
        .requestPanel()
    }

    private func moment(_ label: String, day: String, at: String?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(BGFont.sans(15)).foregroundStyle(BGColor.ink2)
            Text(Dates.day(day)).font(BGFont.sans(17, weight: .semibold))
            if let stay, let at {
                Text(Dates.moment(at, timeZone: stay.timeZone))
                    .font(BGFont.sans(13))
                    .foregroundStyle(BGColor.ink2)
            } else if isLoadingStay {
                SkeletonText(width: 96, line: 15)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var moneyCard: some View {
        let cleaning = booking.cleaningFeeCents ?? 0
        return VStack(spacing: 12) {
            line(booking.stayLine, Money.format(cents: booking.stayAmountCents))
            if cleaning > 0 {
                line("Cleaning fee, refunded for chore photos you do not reject", Money.format(cents: cleaning))
            }
            BGDivider()
            line(booking.totalLabel, Money.format(cents: booking.totalCents), weight: .semibold)
        }
        .foregroundStyle(BGColor.ink)
        .requestPanel()
    }

    private func line(_ title: String, _ value: String, weight: Font.Weight = .regular) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
            Spacer(minLength: 0)
            Text(value).monospacedDigit().fixedSize()
        }
        .font(BGFont.sans(15, weight: weight))
    }

    private var answerNote: String {
        isApprovable
            ? "Answer within 12 hours, or by check-in if that is sooner. They are charged only if you approve."
            : "We are still confirming the hold on their card."
    }

    private var decide: some View {
        VStack(spacing: 12) {
            Text(answerNote)
                .font(BGFont.sans(15))
                .foregroundStyle(BGColor.ink2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if denying {
                DenyReasonField(guest: booking.guest, reason: $reason)
                HStack(spacing: 12) {
                    BGButton("Back", variant: .ghost, fullWidth: true) { denying = false }
                        .disabled(answering != nil)
                    TapOnly({ Task { await answer(.deny) } }) { tap in
                        BGButton("Deny request", variant: .deny, isLoading: answering == .deny, fullWidth: true, action: tap)
                    }
                    .disabled(RequestAnswer.written(reason).isEmpty)
                }
            } else {
                HStack(spacing: 12) {
                    TapOnly({ denying = true }) { tap in
                        BGButton("Deny", variant: .deny, fullWidth: true, action: tap)
                    }
                    .disabled(answering != nil)
                    TapOnly({ Task { await answer(.approve) } }) { tap in
                        BGButton("Approve", variant: .approve, isLoading: answering == .approve, fullWidth: true, action: tap)
                    }
                    .disabled(!isApprovable || answering != nil)
                }
            }
            lapsed
            messaging
        }
    }

    @ViewBuilder
    private var lapsed: some View {
        if idLapsed { IDLapsedNotice() }
    }

    private var messaging: some View {
        BGButton("Message \(booking.guest)", variant: .secondary, isLoading: isMessaging, fullWidth: true) {
            Task { await openMessages() }
        }
    }

    @ViewBuilder
    private var photos: some View {
        switch cashback {
        case .loading:
            ChorePhotosSkeleton()
        case .failed where hasPhotos:
            EmptyPanel(image: "camp-lantern.webp", title: "Chore photos did not load", message: "Check your connection and try again.", actionLabel: "Try again") {
                Task { await load() }
            }
        case .ready(let trip?) where !trip.bundles.isEmpty:
            photoReview(trip)
        case .ready, .failed:
            EmptyView()
        }
    }

    private func photoReview(_ trip: HostCashback) -> some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            Text("Chore photos")
                .font(BGFont.sans(22, weight: .medium, relativeTo: .title2))
                .accessibilityAddTraits(.isHeader)
            Text(lede(trip))
                .font(BGFont.sans(15))
                .foregroundStyle(BGColor.ink2)
            if let reviewed {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(Text("\(reviewed.label).").fontWeight(.semibold)) \(reviewed.text)")
                        .font(BGFont.sans(15))
                        .foregroundStyle(BGColor.ink2)
                    BGButton("Dismiss", variant: .ghost, size: .sm) { self.reviewed = nil }
                        .padding(.leading, -14)
                }
            }
            if trip.isReviewOpen {
                ForEach(trip.waiting, id: \.task.key) { item in
                    taskCard(item.task, bundle: item.bundle, in: trip)
                }
            }
            HStack {
                Text("\(trip.moneyBackName) \(trip.outcome)")
                Spacer()
                Text("\(Money.format(cents: trip.shownCents)) of \(Money.format(cents: trip.capCents))")
                    .monospacedDigit()
            }
            .font(BGFont.sans(15, weight: .medium))
        }
        .foregroundStyle(BGColor.ink)
    }

    private func lede(_ trip: HostCashback) -> String {
        let deadline = Dates.moment(trip.settlesAt, timeZone: stay?.timeZone ?? TimeZone.current.identifier)
        if !trip.isReviewOpen { return "Review closed on \(deadline)." }
        if trip.waiting.isEmpty {
            let hasReviewed = trip.bundles.flatMap(\.tasks).contains { $0.status != "todo" }
            return hasReviewed ? "All photos reviewed." : "No photos sent yet."
        }
        let outcome = (trip.cleaningFeeCents ?? 0) > 0
            ? "share of the cleaning fee goes back to your guest."
            : "cash back comes out of your payout."
        return "Reject anything not done by \(deadline). After that, photos you have not rejected count and their \(outcome)"
    }

    private func taskCard(_ task: HostCashback.Task, bundle: String, in trip: HostCashback) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            BGColor.sunken
                .aspectRatio(4 / 3, contentMode: .fit)
                .overlay {
                    if let url = task.photoUrl.flatMap(ReservationView.photoURL) {
                        BGCardPhotos([url], isPageable: false)
                    } else {
                        Text("Photo preview is not available.")
                            .font(BGFont.sans(14))
                            .foregroundStyle(BGColor.ink3)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: BGRadius.photo, style: .continuous))
                .allowsHitTesting(false)
                .accessibilityLabel(Text("Guest photo of \(task.label.lowercased())"))
            VStack(alignment: .leading, spacing: 10) {
                Text(task.label).font(BGFont.sans(18, weight: .semibold))
                Text([bundle, task.hint ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(BGFont.sans(14))
                    .foregroundStyle(BGColor.ink2)
                if task.submissionId == nil {
                    Text("We cannot review this photo yet. Pull down to refresh and try again.")
                        .font(BGFont.sans(14))
                        .foregroundStyle(BGColor.error)
                } else if rejecting == task.key {
                    BGTextField(
                        "Why are you rejecting this photo?",
                        text: $note,
                        error: noteError ? LocalizedStringKey(PhotoReview.noteRequired) : nil
                    )
                    .onChange(of: note) {
                        if note.count > PhotoReview.maximumNote { note = String(note.prefix(PhotoReview.maximumNote)) }
                        if !RequestAnswer.written(note).isEmpty { noteError = false }
                    }
                    HStack(spacing: 10) {
                        BGButton("Reject photo", variant: .danger, size: .md, isLoading: reviewing?.key == task.key) {
                            Task { await review(task, .reject, in: trip) }
                        }
                        .disabled(reviewing != nil && reviewing?.key != task.key)
                        BGButton("Cancel", variant: .ghost, size: .sm) { rejecting = nil }
                            .disabled(reviewing != nil)
                    }
                } else {
                    HStack(spacing: 10) {
                        BGButton("Accept", size: .md, isLoading: reviewing?.key == task.key) {
                            Task { await review(task, .approve, in: trip) }
                        }
                        .disabled(reviewing != nil)
                        BGButton("Reject", variant: .danger, size: .md) {
                            rejecting = task.key
                            note = ""
                            noteError = false
                        }
                        .disabled(reviewing != nil)
                    }
                }
            }
            .padding(.top, 14)
        }
    }

    private static func photoURL(_ value: String) -> URL? {
        if value.hasPrefix("http") { return URL(string: value) }
        #if DEBUG
        return Bundle.main.url(forResource: value, withExtension: nil)
        #else
        return nil
        #endif
    }

    private func load() async {
        stay = try? await api.stay(bookingID: booking.id)
        isLoadingStay = false
        guard !isRequest else { return }
        do {
            cashback = .ready(try await api.hostCashback(bookingID: booking.id))
        } catch is CancellationError {
        } catch {
            if case .ready = cashback { return }
            cashback = .failed
        }
    }

    private func refresh() async {
        if !api.isSample { await reloadBooking() }
        await load()
    }

    private func reloadBooking() async {
        guard let fresh = try? await api.booking(id: original.id) else { return }
        latest = fresh
        onAnswered(fresh)
    }

    private func answer(_ verdict: Verdict) async {
        guard answering == nil else { return }
        answering = verdict
        idLapsed = false
        notice = nil
        do {
            let answered = try await api.answer(booking, verdict, reason: reason)
            latest = answered
            denying = false
            notice = RequestAnswer.notice(verdict, guest: answered.guest)
            onAnswered(answered)
            answering = nil
            await load()
        } catch is CancellationError {
            answering = nil
        } catch {
            switch RequestAnswer.Refusal(guest: booking.guest, error: error) {
            case .needsID: idLapsed = true
            case .message(let text): BGErrorToast.show(text)
            }
            answering = nil
            await refresh()
        }
    }

    private func review(_ task: HostCashback.Task, _ decision: PhotoDecision, in trip: HostCashback) async {
        guard let submissionID = task.submissionId, reviewing == nil else { return }
        let written = decision == .reject ? RequestAnswer.written(note) : ""
        noteError = decision == .reject && written.isEmpty
        if noteError { return }
        reviewing = (task.key, decision)
        do {
            try await api.reviewPhoto(submissionID: submissionID, decision: decision, note: written)
            reviewed = (task.label, PhotoReview.result(decision, chargesCleaningFee: (trip.cleaningFeeCents ?? 0) > 0))
            rejecting = nil
            note = ""
            if api.isSample {
                cashback = .ready(trip.marking(taskKey: task.key, decision: decision))
                reviewing = nil
                return
            }
        } catch is CancellationError {
        } catch {
            BGErrorToast.show(PhotoReview.describe(error))
        }
        reviewing = nil
        await load()
    }

    private func openMessages() async {
        guard !isMessaging else { return }
        isMessaging = true
        defer { isMessaging = false }
        if await !message() {
            BGErrorToast.show(RequestAnswer.messagesDidNotOpen)
        }
    }
}

private extension View {
    func requestPanel() -> some View {
        padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                BGShadow.raised(RoundedRectangle(cornerRadius: BGRadius.actionCard, style: .continuous).fill(BGColor.card))
            }
    }
}
