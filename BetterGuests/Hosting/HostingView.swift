import BetterGuestsUI
import SwiftUI

private enum HostTab: String, CaseIterable {
    case overview, payouts

    var label: String { rawValue.capitalized }
}

struct HostingView: View {
    let model: HostingModel
    let cover: (String) -> URL?
    let openReservation: (Booking) -> Void
    let openRequests: () -> Void
    let openListing: (String?) -> Void
    let openDiscounts: () -> Void
    let reload: () -> Void
    let onBack: (() -> Void)?

    @State private var tab = HostTab.overview
    @State private var picked = CalendarDay.today
    @State private var stub: String?
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .largeTitle) private var scaledChipWidth: CGFloat = Self.chipWidth
    @ScaledMetric(relativeTo: .largeTitle) private var scaledChipHeight: CGFloat = Self.chipHeight

    private static let gutter: CGFloat = 16
    private static let stripLength = 14
    private static let chipWidth: CGFloat = 48
    private static let chipHeight: CGFloat = 68

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BGSpace.card) {
                switch model.state {
                case .loading:
                    HostingSkeleton()
                case .failed:
                    EmptyPanel(image: "camp-lantern.webp", title: "Hosting didn’t load", message: "Check your connection.", actionLabel: "Try again", action: reload)
                case .ready:
                    if tab == .overview {
                        overview
                    } else {
                        EmptyPanel(image: "leather-suitcase.png", title: "Payouts are on the website")
                    }
                }
            }
            .padding(.horizontal, Self.gutter)
            .padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
        .refreshable { reload() }
        .safeAreaInset(edge: .top, spacing: 0) { toggle }
        .background(BGColor.ground)
        .solidStatusBar()
        .stubNotice($stub)
    }

    private var toggle: some View {
        VStack(spacing: 0) {
            if let onBack {
                BGTopBar("Hosting", isHeading: true, onBack: onBack)
                    .padding(.horizontal, Self.gutter)
            }
            BGSegmented(
                "Hosting",
                options: HostTab.allCases.map { BGSegmentOption($0, label: $0.label) },
                selection: $tab
            )
            .padding(.horizontal, Self.gutter)
            .padding(.vertical, 8)
        }
        .background(BGColor.ground)
    }

    @ViewBuilder
    private var overview: some View {
        rail
        if !model.requests.isEmpty { requests }
        if model.stays.isEmpty {
            EmptyPanel(image: "guests.png", title: "Nothing booked yet")
        } else {
            week
        }
    }

    private var rail: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(model.listings) { listing in
                        railTile(listing.title) {
                            openListing(listing.id)
                        } face: {
                            CoverThumb(url: cover(listing.id), side: 76, radius: BGRadius.card)
                                .overlay {
                                    if cover(listing.id) == nil {
                                        Image(systemName: "house")
                                            .font(.system(size: 24, weight: .light))
                                            .foregroundStyle(BGColor.ink3)
                                    }
                                }
                        }
                    }
                    railTile("New listing") {
                        stub = "Creating a listing is not in the app yet"
                    } face: {
                        Image(systemName: "plus")
                            .font(.system(size: 22, weight: .light))
                            .foregroundStyle(BGColor.ink)
                            .frame(width: 76, height: 76)
                            .background(BGColor.sunken, in: RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous))
                    }
                }
            }
            .contentMargins(.horizontal, Self.gutter, for: .scrollContent)
            .scrollIndicators(.hidden)
            .padding(.horizontal, -Self.gutter)
            HStack(spacing: 20) {
                BGButton("Manage listings", variant: .link, size: .sm) { openListing(nil) }
                BGButton("Guest discounts", variant: .link, size: .sm, action: openDiscounts)
            }
        }
    }

    private func railTile<Face: View>(_ name: String, action: @escaping () -> Void, @ViewBuilder face: () -> Face) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                face()
                Text(name)
                    .font(BGFont.sans(12))
                    .foregroundStyle(BGColor.ink)
                    .lineLimit(textSize.isAccessibilitySize ? 2 : 1)
                    .multilineTextAlignment(.center)
                    .frame(width: textSize.isAccessibilitySize ? 120 : 80)
            }
        }
        .buttonStyle(BGPressStyle())
    }

    private var requests: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                heading("Booking requests")
                Spacer(minLength: 0)
                BGButton("See all", variant: .link, size: .sm, action: openRequests)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(model.requests) { booking in
                        stayCard(booking, showsListing: true)
                            .frame(width: 244)
                    }
                }
            }
            .contentMargins(.horizontal, Self.gutter, for: .scrollContent)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .padding(.horizontal, -Self.gutter)
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(BGFont.sans(19, weight: .medium))
            .foregroundStyle(BGColor.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private func stayCard(_ booking: Booking, showsListing: Bool) -> some View {
        Button {
            openReservation(booking)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(booking.guest).font(BGFont.sans(16, weight: .semibold))
                Text(Dates.shortRange(booking.startsOn, booking.endsOn)).font(BGFont.sans(14))
                if let tag = booking.guestTag { GuestTierTag(text: tag) }
                if showsListing {
                    Text(booking.listingTitle).font(BGFont.sans(13)).foregroundStyle(BGColor.ink2)
                }
                if booking.status == .pending {
                    Text("Waiting for payment").font(BGFont.sans(13)).foregroundStyle(BGColor.ink2)
                }
            }
            .lineLimit(1)
            .foregroundStyle(BGColor.ink)
            .padding(BGSpace.control)
            .frame(maxWidth: .infinity, alignment: .leading)
            .liftedCard(radius: BGRadius.card)
        }
        .buttonStyle(BGPressStyle())
    }

    private var week: some View {
        let arriving = model.stays.filter { CalendarDay(iso: $0.startsOn) == picked }
        let leaving = model.stays.filter { CalendarDay(iso: $0.endsOn) == picked }
        let staying = model.stays.filter {
            guard let start = CalendarDay(iso: $0.startsOn), let end = CalendarDay(iso: $0.endsOn) else { return false }
            return start < picked && picked < end
        }
        let sections = [("Arriving", arriving), ("Leaving", leaving), ("Staying", staying)].filter { !$0.1.isEmpty }
        return VStack(alignment: .leading, spacing: BGSpace.control) {
            heading(picked.formatted("MMMMyyyy"))
            dayStrip
            ForEach(sections, id: \.0) { section in
                VStack(alignment: .leading, spacing: 8) {
                    Text(section.0)
                        .font(BGFont.sans(13, weight: .medium))
                        .foregroundStyle(BGColor.ink2)
                    ForEach(section.1) { booking in stayCard(booking, showsListing: true) }
                }
            }
            if sections.isEmpty {
                Text("No guests on this day.")
                    .font(BGFont.sans(14))
                    .foregroundStyle(BGColor.ink2)
            }
        }
    }

    private var dayStrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(0..<Self.stripLength, id: \.self) { offset in
                    dayChip(CalendarDay.today.adding(days: offset))
                }
            }
        }
        .contentMargins(.horizontal, Self.gutter, for: .scrollContent)
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Self.gutter)
    }

    private func dayChip(_ day: CalendarDay) -> some View {
        let isPicked = day == picked
        let isBusy = model.stays.contains {
            CalendarDay(iso: $0.startsOn) == day || CalendarDay(iso: $0.endsOn) == day
        }
        return Button {
            picked = day
        } label: {
            VStack(spacing: 4) {
                Text(day.formatted("EEE")).font(BGFont.sans(12))
                Text("\(day.number)").font(BGFont.sans(17, weight: .semibold)).monospacedDigit()
                Circle()
                    .fill(isBusy ? (isPicked ? BGColor.onPrimary : BGColor.accent) : .clear)
                    .frame(width: 5, height: 5)
            }
            .foregroundStyle(isPicked ? BGColor.onPrimary : BGColor.ink)
            .frame(width: max(Self.chipWidth, scaledChipWidth), height: max(Self.chipHeight, scaledChipHeight))
            .background(isPicked ? BGColor.primary : BGColor.sunken, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(BGPressStyle())
        .accessibilityLabel(Text(day.formatted("EEEEMMMMd") + (isBusy ? ", has check-ins or checkouts" : "")))
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }
}
