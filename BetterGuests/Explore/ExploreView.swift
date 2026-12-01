import BetterGuestsUI
import SwiftUI

struct ExploreView: View {
    @Bindable var model: ExploreModel
    let open: (Listing) -> Void

    @State private var showsSearch = LaunchOptions.flag("search")
    @State private var showsFilters = LaunchOptions.flag("filters")
    @State private var asksSignIn = false

    private static let gutter: CGFloat = 16

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                hero
                VStack(spacing: 36) { results }
                    .padding(.horizontal, Self.gutter)
                if model.usesFixtures {
                    Text("Sample stays for development")
                        .font(BGFont.sans(13))
                        .foregroundStyle(BGColor.ink3)
                }
            }
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await model.load() }
        .ignoresSafeArea(edges: .top)
        .sheet(isPresented: $showsSearch) {
            SearchSheet(model: model)
        }
        .sheet(isPresented: $showsFilters) {
            FiltersSheet(model: model)
        }
        .signInNotice(isPresented: $asksSignIn)
    }

    private var hero: some View {
        Color(red: 0.12, green: 0.11, blue: 0.09)
            .containerRelativeFrame(.vertical) { height, _ in min(height * 0.6, 640) }
            .overlay {
                Image(uiImage: UIImage.bundled("explore-hero.jpg"))
                    .resizable()
                    .scaledToFill()
            }
            .overlay {
                LinearGradient(
                    colors: [.black.opacity(0.65), .black.opacity(0.25), .black.opacity(0.55)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .clipped()
            .overlay {
                Text("Better guests\nGet rewarded here")
                    .font(BGFont.serif(40))
                    .tracking(BGFont.serifTracking(40))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 24)
                    .padding(.top, 56)
                    .accessibilityAddTraits(.isHeader)
            }
            .overlay(alignment: .top) {
                HStack(spacing: 10) {
                    searchPill
                    if model.showsResults { filterButton }
                }
                .padding(.horizontal, Self.gutter)
                .padding(.top, 68)
            }
    }

    private var searchPill: some View {
        Button {
            showsSearch = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                Text(searchSummary).lineLimit(1)
            }
            .font(BGFont.sans(15, weight: .medium))
            .foregroundStyle(Color(red: 0.12, green: 0.11, blue: 0.09))
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(.white, in: Capsule())
            .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
        }
        .buttonStyle(BGPressStyle())
    }

    private var filterButton: some View {
        let count = model.filters.activeCount
        return Button {
            showsFilters = true
        } label: {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Color(red: 0.12, green: 0.11, blue: 0.09))
                .frame(width: 52, height: 52)
                .background(.white, in: Circle())
                .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
                .overlay(alignment: .topTrailing) {
                    if count > 0 {
                        Text("\(count)")
                            .font(BGFont.sans(11, weight: .semibold))
                            .foregroundStyle(BGColor.bubbleSentInk)
                            .frame(width: 18, height: 18)
                            .background(BGColor.bubbleSent, in: Circle())
                    }
                }
        }
        .buttonStyle(BGPressStyle())
        .accessibilityLabel(count > 0 ? "Filters, \(count) active" : "Filters")
    }

    private var searchSummary: String {
        guard model.isSearching else { return "Start your search" }
        let place = model.query.isEmpty ? "Anywhere" : model.query
        let flex = model.flex == .exact ? "" : " (\(model.flex.label))"
        let dates = model.dates.start == nil ? "" : model.dates.summary + flex
        let people = model.guests > 0 ? " · \(model.guests) \(model.guests == 1 ? "guest" : "guests")" : ""
        let when = dates.isEmpty ? "" : " · \(dates)"
        return place + when + people
    }

    @ViewBuilder
    private var results: some View {
        switch model.state {
        case .loading:
            BGRowSkeleton(gutter: Self.gutter)
            BGRowSkeleton(gutter: Self.gutter)
        case .failed(let message):
            EmptyPanel(image: "camp-lantern.webp", title: "Stays did not load", message: message, actionLabel: "Try again") {
                Task { await model.load() }
            }
        case .ready(let listings) where listings.isEmpty:
            EmptyPanel(
                image: "house.webp",
                title: "No stays yet",
                message: "There are no listings to show right now. Check back soon.",
                actionLabel: "Check again"
            ) {
                Task { await model.load() }
            }
        case .ready(let listings):
            if model.showsResults {
                searchResults(model.matches(in: listings))
            } else {
                ForEach(Regions.group(listings)) { group in row(group) }
            }
        }
    }

    private func row(_ group: RegionGroup) -> some View {
        BGStayRow(group.title, gutter: Self.gutter, onSeeAll: { model.query = group.name }) {
            ForEach(group.listings) { listing in
                BGStayTile(
                    title: listing.title,
                    images: listing.cardPhotoURLs,
                    meta: listing.bedsLabel,
                    price: listing.tilePrice,
                    rating: listing.rating?.average,
                    reviewCount: listing.rating?.count ?? 0,
                    isNew: listing.isNew,
                    badge: listing.badge,
                    onFavoriteToggle: { asksSignIn = true },
                    action: { open(listing) }
                )
            }
        }
    }

    @ViewBuilder
    private func searchResults(_ matches: [Listing]) -> some View {
        HStack {
            Text("\(matches.count) \(matches.count == 1 ? "stay" : "stays")")
                .font(BGFont.sans(19, weight: .medium))
                .foregroundStyle(BGColor.ink)
            Spacer()
            BGButton("Clear", variant: .ghost, size: .sm) { model.clearSearch() }
        }
        if matches.isEmpty {
            EmptyPanel(image: "house.webp", title: "No stays match", message: "Try another place or loosen your filters.", actionLabel: "Clear search") {
                model.clearSearch()
            }
        } else {
            ForEach(matches) { listing in
                BGListingCard(
                    title: listing.title,
                    images: listing.cardPhotoURLs,
                    meta: "\(listing.place) · \(listing.bedsLabel)",
                    rating: listing.rating?.average,
                    reviewCount: listing.rating?.count ?? 0,
                    isNew: listing.isNew,
                    price: listing.price.map { Money.format(cents: $0.nightlyCents) },
                    badge: listing.badge,
                    onFavoriteToggle: { asksSignIn = true },
                    action: { open(listing) }
                )
            }
        }
    }
}
