import BetterGuestsUI
import SwiftUI

struct TripsView: View {
    let api: MemberAPI
    let cover: (String) -> URL?
    let open: (Booking) -> Void
    let explore: () -> Void

    @State private var bookings = Loadable<[Booking]>.loading
    @State private var tab = LaunchOptions.string("trips") ?? "upcoming"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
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
                content
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
        }
        .solidStatusBar()
        .refreshable { await load() }
        .task { await load() }
    }

    @ViewBuilder
    private var content: some View {
        switch bookings {
        case .loading:
            ForEach(0..<3, id: \.self) { _ in BGSkeleton(height: 138, radius: 22) }
        case .failed:
            StateMessage(title: "We could not load your trips", message: "Check your connection and try again.", actionLabel: "Try again") {
                Task { await load() }
            }
        case .ready(let all):
            groups(TripGroups(all))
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
                ForEach(trips) { trip in row(trip) }
            }
        }
    }

    private func row(_ trip: Booking) -> some View {
        Button { open(trip) } label: {
            HStack(spacing: 18) {
                CoverThumb(url: cover(trip.listingId), side: 112)
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(BGColor.onPrimary, lineWidth: 3)
                    }
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 6)
                VStack(alignment: .leading, spacing: 3) {
                    Text(trip.listingTitle).font(BGFont.sans(18, weight: .semibold))
                    Text(trip.dateRange).font(BGFont.sans(14))
                    Text(trip.place).font(BGFont.sans(14)).foregroundStyle(BGColor.ink2)
                    Text(trip.status.tripLabel)
                        .font(BGFont.sans(13, weight: .medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(BGColor.sunken, in: Capsule())
                        .padding(.top, 5)
                }
                .foregroundStyle(BGColor.ink)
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
            bookings = .ready(try await api.bookings())
        } catch {
            bookings = .failed
        }
    }
}
