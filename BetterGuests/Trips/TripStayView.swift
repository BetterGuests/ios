import BetterGuestsUI
import SwiftUI

struct TripStayView: View {
    let listing: Listing?
    let actions: TripActions
    let details: (Booking) -> Void

    @State private var model: TripModel
    @State private var now = Date.now
    @State private var fetched: Listing?
    @State private var detent = LaunchOptions.string("sheet").flatMap(TripSheetDetent.init(rawValue:)) ?? .half
    @Environment(RealtimeClient.self) private var realtime
    @Environment(\.dismiss) private var dismiss

    init(booking: Booking, api: MemberAPI, listing: Listing?, actions: TripActions, details: @escaping (Booking) -> Void) {
        self.listing = listing
        self.actions = actions
        self.details = details
        _model = State(initialValue: TripModel(booking: booking, api: api))
    }

    private var booking: Booking { model.booking }
    private var stayListing: Listing? { listing ?? fetched }
    private var city: String { booking.listingCity.flatMap { $0.isEmpty ? nil : $0 } ?? "Your trip" }

    var body: some View {
        GeometryReader { proxy in
            let available = proxy.size.height
            let bottomInset = proxy.safeAreaInsets.bottom
            ZStack(alignment: .bottom) {
                TripMap(
                    spots: TripSpot(booking: booking, listing: stayListing).map { [$0] } ?? [],
                    coveredHeight: min(detent.height(in: available), TripSheetDetent.half.height(in: available)),
                    open: { _ in }
                )
                .ignoresSafeArea()
                TripSheet(detent: $detent, available: available, bottomInset: bottomInset) {
                    BGTopBar(onBack: { dismiss() }) {
                        PageHeading(title: city)
                    }
                    .frame(height: 52, alignment: .top)
                } content: {
                    ScrollView {
                        content
                            .padding(.horizontal, 16)
                            .padding(.top, 4)
                            .padding(.bottom, 24 + bottomInset)
                    }
                    .refreshable { await model.refresh() }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await model.refresh() }
        .task {
            if listing == nil { fetched = try? await model.api.client.listing(id: booking.listingId) }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: TripModel.refreshInterval)
                guard !Task.isCancelled else { return }
                now = .now
                await model.refresh()
            }
        }
        .task {
            for await event in realtime.events(model.api) {
                if event == .ready || event == .booking || event == .other("notification") {
                    await model.refresh()
                }
            }
        }
    }

    private var content: some View {
        let card = model.card(now: now)
        return VStack(alignment: .leading, spacing: 16) {
            if let notice = model.notice { BGBanner(.info, message: notice) }
            stayCard
            if model.isLoadingStay {
                BGSkeleton(height: 220, radius: BGRadius.card)
            } else {
                if let stay = model.stay, !["awaiting_confirmation", "cancelled"].contains(stay.phase) {
                    TripTimeline(stay: stay)
                }
                TripHeader(card: card)
                TripActionButton(model: model, action: card.action, listing: stayListing, actions: actions)
                if booking.status == .confirmed, model.stay?.phase != "checked_out", let arrival = model.stay?.arrival {
                    TripArrivalPart(title: "Getting in", arrival: arrival)
                }
                if model.detailsFailed {
                    BGButton("Load check-in details again", variant: .secondary, size: .md, fullWidth: true) {
                        Task { await model.loadDetails() }
                    }
                }
            }
            BGRow("Reservation details", showsDivider: false, action: { details(booking) }) {
                Image(systemName: "doc.text")
            }
            .padding(.horizontal, 16)
            .liftedCard()
            TravelStampView(
                stamp: TravelStamp(
                    id: booking.id,
                    city: city,
                    region: booking.listingRegion ?? "",
                    when: Dates.monthYear(String(booking.startsOn.prefix(10)) + "T00:00:00Z")
                ),
                style: StampStyle.cycle[0]
            )
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(BGColor.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var stayCard: some View {
        VStack(spacing: 12) {
            Button {
                if let stayListing { actions.showListing(stayListing) }
            } label: {
                HStack(spacing: 16) {
                    CoverThumb(url: stayListing?.cardPhotoURLs.first, side: 112, radius: BGRadius.nested)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(booking.listingTitle).font(BGFont.sans(18, weight: .semibold))
                        Text("Hosted by \(booking.host)").font(BGFont.sans(15)).foregroundStyle(BGColor.ink2)
                        Text(Dates.shortRange(booking.startsOn, booking.endsOn))
                            .font(BGFont.sans(14))
                            .foregroundStyle(BGColor.ink2)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .buttonStyle(BGPressStyle())
            if let stayListing, let url = ShareLinkTarget.url(for: stayListing) {
                BGDivider()
                ShareLink(item: url) {
                    Label("Share listing", systemImage: "square.and.arrow.up")
                        .font(BGFont.sans(15, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(BGColor.sunken, in: RoundedRectangle(cornerRadius: BGRadius.nested, style: .continuous))
                }
                .buttonStyle(BGPressStyle())
            }
        }
        .padding(12)
        .liftedCard()
    }
}

struct TripTimeline: View {
    let stay: TripStay

    var body: some View {
        VStack(spacing: 12) {
            row("Check-in", prefix: "After", at: stay.checkInAt, door: "door-open.webp")
            row("Checkout", prefix: "Before", at: stay.checkOutAt, door: "door-closed.webp")
        }
    }

    private func row(_ title: String, prefix: String, at iso: String, door: String) -> some View {
        HStack(spacing: 12) {
            VStack(spacing: 6) {
                Text(Dates.part(iso, "EEE", timeZone: stay.timeZone))
                    .font(BGFont.sans(15, weight: .semibold))
                Text(Dates.part(iso, "d", timeZone: stay.timeZone))
                    .font(BGFont.sans(17, weight: .medium))
                    .monospacedDigit()
                    .frame(width: 44, height: 44)
                    .background(BGColor.sunken, in: Circle())
            }
            .frame(width: 52)
            HStack(spacing: 16) {
                Image(uiImage: .bundled(door))
                    .resizable()
                    .scaledToFit()
                    .padding(6)
                    .frame(width: 68, height: 68)
                    .background(BGColor.sunken, in: RoundedRectangle(cornerRadius: BGRadius.nested, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(BGFont.sans(19, weight: .semibold))
                    Text("\(prefix) \(Dates.part(iso, "jmm", timeZone: stay.timeZone))")
                        .font(BGFont.sans(16))
                        .foregroundStyle(BGColor.ink2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14)
            .liftedCard()
        }
        .accessibilityElement(children: .combine)
    }
}
