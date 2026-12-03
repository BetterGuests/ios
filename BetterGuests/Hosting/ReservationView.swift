import BetterGuestsUI
import SwiftUI

struct ReservationView: View {
    private let original: Booking
    private let api: MemberAPI
    private let message: () async -> Bool
    private let onAnswered: (Booking) -> Void
    private let review: (String) -> Void

    @State private var latest: Booking?
    @State private var reputation = GuestReputation()
    @State private var stay: TripStay?
    @State private var isLoadingStay = true
    @State private var denying = LaunchOptions.flag("denying")
    @State private var reason = ""
    @State private var answering: Verdict?
    @State private var idLapsed = false
    @State private var notice: String?
    @State private var isMessaging = false
    @State private var trip: TripModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    init(
        booking: Booking,
        api: MemberAPI,
        message: @escaping () async -> Bool,
        onAnswered: @escaping (Booking) -> Void,
        review: @escaping (String) -> Void
    ) {
        original = booking
        self.api = api
        self.message = message
        self.onAnswered = onAnswered
        self.review = review
        _trip = State(initialValue: TripModel(booking: booking, api: api))
    }

    private var booking: Booking {
        if trip.booking.status == .cancelled { return trip.booking }
        return latest ?? original
    }
    private var isRequest: Bool { booking.status == .requested }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: BGSpace.card) {
                    BGTopBar(
                        isRequest ? "Booking request" : booking.guest,
                        isHeading: true,
                        onBack: { dismiss() },
                        isClose: true
                    )
                    if let notice { BGBanner(.info, message: notice) }
                    if isRequest {
                        guest
                        summaryCard
                        stayCard
                        moneyCard
                        decide.id("decide")
                    } else {
                        if let tripNotice = trip.notice { BGBanner(.info, message: tripNotice) }
                        tripCard
                        guest
                        summaryCard
                        lapsed
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 24)
                .padding(.bottom, 12)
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
        .loadsReputation(bookingID: original.id, api: api, into: $reputation)
        .onChange(of: trip.booking.status) { onAnswered(trip.booking) }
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
                if let tag = booking.guestTag { GuestTierTag(text: tag) }
                if !isRequest {
                    Text(booking.status.reservationLabel)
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
        VStack(spacing: 12) {
            line(booking.stayLine, Money.format(cents: booking.listedStayCents))
            if let discount = booking.discount {
                line(discount.line, discount.amount)
            }
            BGDivider()
            line("Total", Money.format(cents: booking.totalCents), weight: .semibold)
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

    @ViewBuilder
    private var summaryCard: some View {
        if let summary = reputation.summary, let text = summary.text {
            GuestSummaryCard(summary: summary, text: text)
        }
    }

    private var tripCard: some View {
        let card = TripCardModel(booking: trip.booking, stay: stay, reviews: trip.reviews)
        return VStack(alignment: .leading, spacing: 24) {
            TripHeader(card: card)
            if card.action == .review {
                BGButton(LocalizedStringKey("Review \(booking.guest)"), size: .md, fullWidth: true) { review(booking.id) }
            } else if card.action == .seeReviews {
                BGButton("See reviews", variant: .secondary, size: .md, fullWidth: true) { review(booking.id) }
            }
            if let address = stay?.address, !address.lines.isEmpty { TripAddressPart(address: address) }
            if booking.status == .confirmed, stay?.phase != "checked_out", let arrival = stay?.arrival {
                TripArrivalPart(title: "What your guest sees", arrival: arrival)
            }
            if !card.steps.isEmpty { TripStepsPart(steps: card.steps) }
            TripMoneyPart(booking: booking, card: card)
            TripPart {
                messaging
                if booking.status == .confirmed {
                    BGButton("Edit check-in details", variant: .secondary, size: .md, fullWidth: true) {
                        if let page = URL(string: "https://better-guests.com/hosting/listings/\(booking.listingId)/arrival") {
                            openURL(page)
                        }
                    }
                }
            }
            if !trip.isAwaitingAnswer { CancellationSection(model: trip) }
        }
        .foregroundStyle(BGColor.ink)
        .padding(BGSpace.control)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liftedCard(radius: BGRadius.card)
    }

    private var decide: some View {
        VStack(spacing: 12) {
            Text("Answer within 12 hours, or by check-in if sooner.")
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
                    .disabled(answering != nil)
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
        BGButton("Message \(booking.guest)", variant: .secondary, size: .md, isLoading: isMessaging, fullWidth: true) {
            Task { await openMessages() }
        }
    }

    private func load() async {
        stay = try? await api.stay(bookingID: booking.id)
        isLoadingStay = false
        guard !isRequest else { return }
        await trip.loadDetails()
        await trip.loadCancellation()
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
        padding(BGSpace.control)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                BGShadow.raised(RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous).fill(BGColor.card))
            }
    }
}
