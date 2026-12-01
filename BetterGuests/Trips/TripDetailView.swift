import BetterGuestsUI
import SwiftUI

struct TripActions {
    var showListing: (Listing) -> Void
    var message: () async -> Void
    var checkout: (Booking, CheckoutEntry) -> Void
    var review: (String) -> Void
}

struct TripDetailView: View {
    let listing: Listing?
    let actions: TripActions

    @State private var model: TripModel
    @State private var isMessaging = false
    @State private var confirmsWithdraw = false
    @State private var stub: String?
    @State private var now = Date.now
    @Environment(RealtimeClient.self) private var realtime
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private static let verifyPage = URL(string: "https://better-guests.com/verify")

    init(booking: Booking, api: MemberAPI, listing: Listing?, actions: TripActions) {
        self.listing = listing
        self.actions = actions
        _model = State(initialValue: TripModel(booking: booking, api: api))
    }

    private var booking: Booking { model.booking }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: BGSpace.control) {
                    BGTopBar("Your trip", onBack: { dismiss() })
                    if let notice = model.notice { BGBanner(.info, message: notice) }
                    listingCard
                    if model.isLoadingStay {
                        BGSkeleton(height: 420, radius: BGRadius.card)
                    } else {
                        tripCard
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .refreshable { await model.refresh() }
            .task {
                await model.refresh()
                if LaunchOptions.flag("withdraw") { Transaction.still { confirmsWithdraw = true } }
                guard LaunchOptions.string("scroll") == "end" else { return }
                try? await Task.sleep(for: .milliseconds(500))
                proxy.scrollTo("end", anchor: .bottom)
            }
        }
        .task { await keepFresh() }
        .task {
            for await event in realtime.events(model.api) {
                if event == .ready || event == .booking || event == .other("notification") {
                    await model.refresh()
                }
            }
        }
        .solidStatusBar()
        .background(BGColor.ground)
        .toolbar(.hidden, for: .navigationBar)
        .stubNotice($stub)
        .modifier(PlainConfirmation(
            isPresented: $confirmsWithdraw,
            title: "Cancel this request?",
            message: "Your dates will be released.",
            confirmLabel: "Cancel request",
            cancelLabel: "Keep request"
        ) {
            Transaction.still { confirmsWithdraw = false }
            Task { await model.withdraw() }
        })
    }

    private func keepFresh() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: TripModel.refreshInterval)
            guard !Task.isCancelled else { return }
            now = .now
            await model.refresh()
        }
    }

    private var listingCard: some View {
        Button {
            if let listing { actions.showListing(listing) }
        } label: {
            HStack(spacing: 18) {
                CoverThumb(url: listing?.cardPhotoURLs.first, side: 88)
                VStack(alignment: .leading, spacing: 3) {
                    Text(booking.listingTitle).font(BGFont.sans(16, weight: .semibold))
                    Text(booking.place).font(BGFont.sans(14)).foregroundStyle(BGColor.ink2)
                    Text(listing == nil ? "Listing unavailable" : "View listing ›")
                        .font(BGFont.sans(13, weight: .medium))
                        .padding(.top, 4)
                }
                .foregroundStyle(BGColor.ink)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .liftedCard(radius: BGRadius.chip)
        }
        .buttonStyle(BGPressStyle())
        .disabled(listing == nil)
    }

    private var tripCard: some View {
        let card = model.card(now: now)
        return VStack(alignment: .leading, spacing: 24) {
            TripHeader(card: card)
            action(card.action)
            if let address = model.stay?.address, !address.lines.isEmpty { TripAddressPart(address: address) }
            if booking.status == .confirmed, model.stay?.phase != "checked_out", let arrival = model.stay?.arrival {
                TripArrivalPart(title: "Getting in", arrival: arrival)
            }
            if !card.steps.isEmpty { TripStepsPart(steps: card.steps) }
            TripMoneyPart(booking: booking, card: card)
            TripPart {
                BGButton(LocalizedStringKey("Message \(booking.host)"), variant: .secondary, size: .md, isLoading: isMessaging, fullWidth: true, action: message)
                if card.canWithdraw {
                    BGButton("Cancel request", variant: .danger, size: .md, isLoading: model.busy == .withdrawing, fullWidth: true) {
                        Transaction.still { confirmsWithdraw = true }
                    }
                }
                if model.detailsFailed {
                    BGButton("Load check-in details again", variant: .secondary, size: .md, fullWidth: true) {
                        Task { await model.loadDetails() }
                    }
                }
                cashBack
            }
            if !model.isAwaitingAnswer { CancellationSection(model: model) }
        }
        .foregroundStyle(BGColor.ink)
        .padding(BGSpace.control)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liftedCard(radius: BGRadius.card)
    }

    @ViewBuilder
    private var cashBack: some View {
        let phase = model.stay?.phase ?? ""
        if ["checked_in", "checked_out", "completed"].contains(phase) {
            BGButton("Cash back photos", variant: .secondary, size: .md, fullWidth: true) {
                actions.checkout(booking, .photos)
            }
        } else if phase == "check_in_open", let trip = model.cashback, trip.canEarn || !trip.verified, trip.maximumCents > 0 {
            BGButton(LocalizedStringKey("Get up to \(Money.format(cents: trip.maximumCents)) back"), variant: .link, size: .md) {
                actions.checkout(booking, .photos)
            }
            .frame(maxWidth: .infinity)
        } else if model.isAwaitingAnswer, booking.guestVerified != true {
            BGButton("Verify your ID to earn money back", variant: .link, size: .md) {
                if let page = Self.verifyPage { openURL(page) }
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func action(_ action: TripAction) -> some View {
        switch action {
        case .none:
            EmptyView()
        case .pay:
            primary("Pay to confirm") { stub = "Payments are not in the app yet. You were not charged." }
        case .checkIn:
            BGButton("Check in", variant: .accent, size: .md, isLoading: model.busy == .checkingIn, fullWidth: true) {
                Task { await model.checkIn() }
            }
        case .checkout:
            primary(model.stay?.phase == "checked_out" ? "Finish checkout" : "Start checkout") {
                actions.checkout(booking, .checkout)
            }
        case .review:
            primary("Leave a review") { actions.review(booking.id) }
        case .seeReviews:
            BGButton("See reviews", variant: .secondary, size: .md, fullWidth: true) {
                actions.review(booking.id)
            }
        case .rebook:
            primary(booking.status == .completed ? "Book again" : "Try other dates") {
                if let listing { actions.showListing(listing) } else { BGErrorToast.show("This stay is no longer listed.") }
            }
        }
    }

    private func primary(_ label: String, action: @escaping () -> Void) -> some View {
        BGButton(LocalizedStringKey(label), variant: .accent, size: .md, fullWidth: true, action: action)
    }

    private func message() {
        guard !isMessaging else { return }
        isMessaging = true
        Task {
            await actions.message()
            isMessaging = false
        }
    }
}
