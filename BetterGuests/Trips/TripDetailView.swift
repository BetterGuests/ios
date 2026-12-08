import BetterGuestsUI
import SwiftUI

struct TripActions {
    var showListing: (Listing) -> Void
    var message: () async -> Void
    var checkout: (Booking) -> Void
    var review: (String) -> Void
}

struct TripDetailView: View {
    let listing: Listing?
    let actions: TripActions

    @State private var model: TripModel
    @State private var isMessaging = false
    @State private var confirmsWithdraw = false
    @State private var now = Date.now
    @State private var fetched: Listing?
    @State private var slide: Int? = 0
    @State private var page: SitePage?
    @Environment(RealtimeClient.self) private var realtime
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    init(booking: Booking, api: MemberAPI, listing: Listing?, actions: TripActions) {
        self.listing = listing
        self.actions = actions
        _model = State(initialValue: TripModel(booking: booking, api: api))
    }

    private var booking: Booking { model.booking }
    private var stayListing: Listing? { listing ?? fetched }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: BGSpace.control) {
                    BGTopBar("", onBack: { dismiss() })
                    if let notice = model.notice { BGBanner(.info, message: notice) }
                    photos
                    heading
                    if model.isLoadingStay {
                        BGSkeleton(height: 420, radius: BGRadius.card)
                    } else {
                        trip
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .foregroundStyle(BGColor.ink)
                .padding(.horizontal, BGSpace.card)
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
            if listing == nil { fetched = try? await model.api.client.listing(id: booking.listingId) }
        }
        .sheet(item: $page) { SitePageView(page: $0) }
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

    private var photos: some View {
        let urls = stayListing?.photoURLs ?? []
        return Color.clear
            .aspectRatio(3 / 2, contentMode: .fit)
            .overlay { PhotoPager(urls: urls, slide: $slide, open: showListing) }
            .overlay(alignment: .bottom) {
                if urls.count > 1 { PageDots(count: urls.count, current: slide ?? 0) }
            }
            .overlay(alignment: .topLeading) {
                Text(booking.status.tripLabel)
                    .font(BGFont.sans(14, weight: .semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(BGColor.card, in: Capsule())
                    .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                    .padding(14)
            }
            .clipShape(RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous))
    }

    private var heading: some View {
        HStack(spacing: BGSpace.control) {
            VStack(alignment: .leading, spacing: 4) {
                Text(booking.listingTitle)
                    .font(BGFont.sans(26, weight: .semibold, relativeTo: .title))
                    .tracking(-0.8)
                    .accessibilityAddTraits(.isHeader)
                if !booking.place.isEmpty {
                    Text(booking.place).font(BGFont.sans(16)).foregroundStyle(BGColor.ink2)
                }
                Text(booking.isGuest ? "Hosted by \(booking.host)" : "Guest: \(booking.guest)")
                    .font(BGFont.sans(16))
                    .foregroundStyle(BGColor.ink2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if booking.isGuest {
                BGAvatar(name: booking.host, url: PhotoLink.url(stayListing?.hostAvatarUrl))
            }
        }
    }

    private var trip: some View {
        let card = model.card(now: now)
        return VStack(alignment: .leading, spacing: 24) {
            if booking.status != .cancelled {
                TripHeader(card: card)
                action(card.action)
            }
            BGRow(booking.isGuest ? "Message host" : "Message guest", showsDivider: false, action: message) {
                Image(systemName: "message.fill")
            }
            .disabled(isMessaging)
            if let address = model.stay?.address, !address.lines.isEmpty { TripAddressPart(address: address) }
            if booking.status == .confirmed, model.stay?.phase != "checked_out", let arrival = model.stay?.arrival {
                TripArrivalPart(title: "Getting in", arrival: arrival)
            }
            if !card.steps.isEmpty { TripStepsPart(steps: card.steps) }
            reservation(card)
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
            if !model.isAwaitingAnswer { CancellationSection(model: model) }
            support
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func reservation(_ card: TripCardModel) -> some View {
        VStack(alignment: .leading, spacing: 28) {
            BGDivider()
            sectionTitle("Reservation details")
            detail("Confirmation code") {
                Text(booking.confirmationCode)
                    .font(BGFont.sans(16))
                    .textSelection(.enabled)
            }
            detail("Cancellation policy") {
                if let headline = model.cancellation?.cancelledHeadline {
                    Text(headline).font(BGFont.sans(16))
                }
                Text(CancellationOptions.policy).font(BGFont.sans(16))
                link("Read more") { page = .terms }
            }
            detail("Price") {
                TripMoneyLines(booking: booking, card: card)
            }
            BGRow("Show listing", showsDivider: false, action: showListing) {
                Image(systemName: "house")
            }
            .disabled(stayListing == nil)
        }
    }

    private var support: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            BGDivider().padding(.bottom, 12)
            sectionTitle("Get support")
            VStack(spacing: 0) {
                BGRow("Contact support", showsDivider: false, action: contactSupport) {
                    Image(systemName: "envelope")
                }
                BGRow("Visit the help center", showsDivider: false, action: { page = .help }) {
                    Image(systemName: "questionmark.circle.fill")
                }
            }
        }
    }

    private func sectionTitle(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(BGFont.sans(22, weight: .semibold, relativeTo: .title2))
            .tracking(-0.5)
            .accessibilityAddTraits(.isHeader)
    }

    private func detail<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(BGFont.sans(16, weight: .semibold)).accessibilityAddTraits(.isHeader)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func link(_ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(BGFont.sans(16, weight: .semibold))
                .underline()
                .frame(minHeight: 44)
        }
        .buttonStyle(BGPressStyle())
    }

    private func showListing() {
        if let stayListing { actions.showListing(stayListing) }
    }

    private func contactSupport() {
        if let url = SupportContact.url(code: booking.confirmationCode) { openURL(url) }
    }

    @ViewBuilder
    private func action(_ action: TripAction) -> some View {
        switch action {
        case .none:
            EmptyView()
        case .checkIn:
            BGButton("Check in", variant: .accent, size: .md, isLoading: model.busy == .checkingIn, fullWidth: true) {
                Task { await model.checkIn() }
            }
        case .checkout:
            primary(model.stay?.phase == "checked_out" ? "Finish checkout" : "Start checkout") {
                actions.checkout(booking)
            }
        case .review:
            primary("Leave a review") { actions.review(booking.id) }
        case .seeReviews:
            BGButton("See reviews", variant: .secondary, size: .md, fullWidth: true) {
                actions.review(booking.id)
            }
        case .rebook:
            primary(booking.status == .completed ? "Book again" : "Try other dates") {
                if stayListing != nil { showListing() } else { BGErrorToast.show("This stay is no longer listed.") }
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

private struct PageDots: View {
    let count: Int
    let current: Int

    private static let limit = 5

    var body: some View {
        let shown = min(count, Self.limit)
        let first = max(0, min(current - shown / 2, count - shown))
        HStack(spacing: 6) {
            ForEach(first..<first + shown, id: \.self) { index in
                Circle()
                    .fill(.white.opacity(index == current ? 1 : 0.55))
                    .frame(width: 7, height: 7)
            }
        }
        .shadow(color: .black.opacity(0.3), radius: 3)
        .padding(.bottom, 12)
        .accessibilityHidden(true)
    }
}
