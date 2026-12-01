import BetterGuestsUI
import SwiftUI

struct TripsView: View {
    let api: MemberAPI
    let listing: (String) -> Listing?
    let open: (Booking) -> Void
    let explore: () -> Void

    @State private var bookings = Loadable<[Booking]>.loading
    @State private var tab = LaunchOptions.string("trips") ?? "upcoming"
    @State private var showsCancelled = LaunchOptions.flag("cancelled")
    @State private var picked: Booking?
    @State private var fetched: [String: Listing] = [:]
    @State private var detent = LaunchOptions.string("sheet").flatMap(TripSheetDetent.init(rawValue:)) ?? .half

    var body: some View {
        GeometryReader { proxy in
            let available = proxy.size.height
            let bottomInset = proxy.safeAreaInsets.bottom
            ZStack(alignment: .bottom) {
                TripMap(
                    spots: spots,
                    coveredHeight: min(detent.height(in: available), TripSheetDetent.half.height(in: available)),
                    open: open
                )
                TripSheet(detent: $detent, available: available, bottomInset: bottomInset) {
                    HStack(spacing: BGSpace.control) {
                        PageHeading(title: "Trips")
                        Spacer()
                        BGSegmented(
                            "Trips",
                            options: [BGSegmentOption("upcoming", label: "Upcoming"), BGSegmentOption("past", label: "Past")],
                            selection: $tab,
                            fullWidth: false
                        )
                    }
                } content: {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            content
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 4)
                        .padding(.bottom, 24 + bottomInset)
                    }
                    .refreshable { await load() }
                }
            }
        }
        .task { await load() }
    }

    private var spots: [TripSpot] {
        guard case .ready(let all) = bookings else { return [] }
        let grouped = TripGroups(all)
        let shown = tab == "upcoming" ? grouped.now + grouped.upcoming : grouped.past
        return shown.compactMap { TripSpot(booking: $0, listing: place($0.listingId)) }
    }

    private func place(_ listingID: String) -> Listing? {
        listing(listingID) ?? fetched[listingID]
    }

    @ViewBuilder
    private var content: some View {
        switch bookings {
        case .loading:
            TripListSkeleton()
        case .failed:
            EmptyPanel(image: "camp-lantern.webp", title: "We could not load your trips", message: "Check your connection and try again.", actionLabel: "Try again") {
                Task { await load() }
            }
        case .ready(let all):
            let grouped = TripGroups(all)
            groups(grouped)
            if !grouped.cancelled.isEmpty { cancelledSection(grouped.cancelled) }
        }
    }

    @ViewBuilder
    private func groups(_ groups: TripGroups) -> some View {
        if tab == "upcoming" {
            if groups.now.isEmpty && groups.upcoming.isEmpty {
                EmptyPanel(
                    image: "leather-suitcase.png",
                    title: "No upcoming trips",
                    message: "When you book a stay, your dates, door code and host live here.",
                    actionLabel: "Find a stay",
                    action: explore
                )
            } else {
                if !groups.now.isEmpty { section("Staying now", groups.now) }
                if !groups.upcoming.isEmpty { section(nil, groups.upcoming) }
            }
        } else if groups.past.isEmpty {
            EmptyPanel(
                image: "leather-suitcase.png",
                title: "No past trips",
                message: "Stays you have finished will be listed here."
            )
        } else {
            section(nil, groups.past)
        }
    }

    private func section(_ title: String?, _ trips: [Booking]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Text(title)
                    .font(BGFont.sans(14, weight: .medium))
                    .foregroundStyle(BGColor.ink2)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 16) {
                ForEach(trips) { trip in row(trip) { open(trip) } }
            }
        }
    }

    private func cancelledSection(_ trips: [Booking]) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            BGDivider()
            Button {
                showsCancelled = true
            } label: {
                HStack(spacing: 16) {
                    Image(systemName: "calendar.badge.minus").font(.system(size: 20))
                    Text("Canceled reservations")
                        .font(BGFont.sans(15, weight: .medium))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(BGColor.ink3)
                }
                .foregroundStyle(BGColor.ink)
                .padding(.horizontal, 20)
                .frame(minHeight: 64)
                .background(BGColor.sunken, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
            .buttonStyle(BGPressStyle())
        }
        .sheet(isPresented: $showsCancelled, onDismiss: openPicked) {
            cancelledSheet(trips)
                .presentationDragIndicator(.visible)
        }
    }

    private func cancelledSheet(_ trips: [Booking]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Spacer()
                    BGCloseButton { showsCancelled = false }
                }
                Text("Canceled reservations")
                    .font(BGFont.sans(28, weight: .medium))
                    .tracking(-1)
                    .foregroundStyle(BGColor.ink)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 16) {
                    ForEach(trips) { trip in
                        row(trip) {
                            picked = trip
                            showsCancelled = false
                        }
                    }
                }
            }
            .padding(16)
        }
        .presentationBackground(BGColor.ground)
        .presentationCornerRadius(BGRadius.sheet)
    }

    private func openPicked() {
        guard let trip = picked else { return }
        picked = nil
        open(trip)
    }

    private func row(_ trip: Booking, action: @escaping () -> Void) -> some View {
        let isOff = trip.status == .cancelled
        return Button(action: action) {
            HStack(spacing: 18) {
                CoverThumb(url: place(trip.listingId)?.cardPhotoURLs.first, side: 112)
                    .opacity(isOff ? 0.55 : 1)
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(BGColor.onPrimary, lineWidth: 3)
                    }
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 6)
                VStack(alignment: .leading, spacing: 3) {
                    Text(trip.listingTitle).font(BGFont.sans(18, weight: .semibold))
                    Text(trip.dateRange).font(BGFont.sans(14)).strikethrough(isOff)
                    Text(trip.place).font(BGFont.sans(14)).foregroundStyle(BGColor.ink2)
                    HStack(spacing: 7) {
                        if isOff {
                            Circle().fill(BGColor.error).frame(width: 8, height: 8)
                        }
                        Text(trip.status.tripLabel)
                    }
                    .font(BGFont.sans(13, weight: .medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(BGColor.sunken, in: Capsule())
                    .padding(.top, 5)
                }
                .foregroundStyle(isOff ? BGColor.ink3 : BGColor.ink)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .liftedCard()
        }
        .buttonStyle(BGPressStyle())
        .accessibilityElement(children: .combine)
    }

    private func load() async {
        do {
            let found = try await api.bookings()
            bookings = .ready(found)
            await fetchMissingListings(for: found)
        } catch {
            bookings = .failed
        }
    }

    private func fetchMissingListings(for bookings: [Booking]) async {
        let missing = Set(bookings.filter(\.isGuest).map(\.listingId)).filter { place($0) == nil }
        for id in missing {
            if let match = try? await api.client.listing(id: id) { fetched[id] = match }
        }
    }
}
