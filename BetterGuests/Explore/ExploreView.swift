import BetterGuestsUI
import SwiftUI

struct ExploreView: View {
    @Bindable var model: ExploreModel
    var openMap: (String) -> Void = { _ in }
    let open: (Listing) -> Void

    @State private var showsSearch = LaunchOptions.flag("search")
    @State private var showsFilters = LaunchOptions.flag("filters")
    @State private var asksSignIn = false
    @State private var scrolledPastHero = false
    @Environment(SessionStore.self) private var session
    @Environment(WishlistStore.self) private var wishlists
    @Environment(GuestDiscountStore.self) private var discounts

    private static let gutter: CGFloat = 16
    private static let scrollSpace = "exploreScroll"
    private static let pinnedBarBottom: CGFloat = 140

    var body: some View {
        ZStack(alignment: .top) {
            scroll
            if !model.showsResults { pinnedSearch }
        }
        .sheet(isPresented: $showsSearch) {
            SearchSheet(model: model)
        }
        .sheet(isPresented: $showsFilters) {
            FiltersSheet(model: model)
        }
        .signInNotice(isPresented: $asksSignIn)
        .task(id: model.searchRequest) { await model.search() }
    }

    private var pinnedSearch: some View {
        searchRow
            .padding(.top, 8)
            .padding(.bottom, 10)
            .background {
                BGColor.ground
                    .ignoresSafeArea(edges: .top)
                    .opacity(scrolledPastHero ? 1 : 0)
                    .animation(.easeOut(duration: 0.2), value: scrolledPastHero)
            }
            .overlay(alignment: .bottom) {
                BGColor.hairline.frame(height: 1).opacity(scrolledPastHero ? 1 : 0)
            }
    }

    private var scroll: some View {
        ScrollView {
            VStack(spacing: 28) {
                if !model.showsResults { hero }
                VStack(spacing: 36) { results }
                    .padding(.horizontal, Self.gutter)
                if !model.showsResults {
                    HomeTrustCards()
                }
                if model.usesFixtures {
                    Text("Sample stays for development")
                        .font(BGFont.sans(13))
                        .foregroundStyle(BGColor.ink3)
                }
            }
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .defaultScrollAnchor(LaunchOptions.string("homescroll").flatMap(Double.init).map { UnitPoint(x: 0, y: $0) })
        .refreshable { await model.load() }
        .ignoresSafeArea(edges: model.showsResults ? [] : .top)
        .coordinateSpace(name: Self.scrollSpace)
        .safeAreaInset(edge: .top, spacing: 0) {
            if model.showsResults { compactHeader }
        }
    }

    private var searchRow: some View {
        HStack(spacing: 10) {
            searchPill
            if model.showsResults { filterButton }
        }
        .padding(.horizontal, Self.gutter)
    }

    private var compactHeader: some View {
        searchRow
            .padding(.vertical, 10)
            .background(BGColor.ground.ignoresSafeArea(edges: .top))
            .overlay(alignment: .bottom) { BGColor.hairline.frame(height: 1) }
    }

    private var hero: some View {
        Color(red: 0.12, green: 0.11, blue: 0.09)
            .containerRelativeFrame(.vertical) { height, _ in min(height * 0.6, 640) }
            .overlay {
                Image(uiImage: UIImage.bundled("explore-hero.jpg"))
                    .resizable()
                    .scaledToFill()
            }
            .overlay { HeroVideo() }
            .overlay {
                LinearGradient(
                    colors: [.black.opacity(0.65), .black.opacity(0.25), .black.opacity(0.55)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .clipped()
            .background {
                GeometryReader { proxy in
                    Color.clear.onChange(of: proxy.frame(in: .named(Self.scrollSpace)).maxY) { _, heroBottom in
                        scrolledPastHero = heroBottom < Self.pinnedBarBottom
                    }
                }
            }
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
    }

    private var searchPill: some View {
        Button {
            showsSearch = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                Text(searchSummary).fixedSize(horizontal: false, vertical: true)
            }
            .font(BGFont.sans(15, weight: .medium))
            .foregroundStyle(Color(red: 0.12, green: 0.11, blue: 0.09))
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(.white, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.black.opacity(0.1), lineWidth: 1))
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
        let dates = model.when.text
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
            EmptyPanel(image: "camp-lantern.webp", title: "Stays didn’t load", message: message, actionLabel: "Try again") {
                Task { await model.load() }
            }
        case .ready(let listings) where listings.isEmpty:
            EmptyPanel(image: "house.webp", title: "No stays yet", actionLabel: "Check again") {
                Task { await model.load() }
            }
        case .ready where model.showsResults && model.isWaitingForSearch:
            BGRowSkeleton(gutter: Self.gutter)
            BGRowSkeleton(gutter: Self.gutter)
        case .ready(let listings):
            if model.showsResults {
                searchResults(model.matches(in: listings))
            } else {
                ForEach(Regions.group(listings)) { group in row(group) }
            }
        }
    }

    private func row(_ group: RegionGroup) -> some View {
        BGStayRow(group.title, gutter: Self.gutter, onSeeAll: { openMap(group.name) }) {
            ForEach(group.listings) { listing in
                BGStayTile(
                    title: listing.title,
                    images: listing.cardPhotoURLs,
                    meta: listing.bedsLabel,
                    price: listing.tilePrice,
                    discount: discounts.label(for: listing.id),
                    rating: listing.rating?.average,
                    reviewCount: listing.rating?.count ?? 0,
                    isNew: listing.isNew,
                    badge: listing.badge,
                    isFavorite: wishlists.isSaved(listing.id),
                    onFavoriteToggle: { save(listing) },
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
            BGButton("Map", variant: .secondary, size: .sm, systemImage: "map") { openMap("") }
            BGButton("Clear", variant: .ghost, size: .sm) { model.clearSearch() }
        }
        if matches.isEmpty, let found = model.serverSearch {
            let empty = SearchEmptyState(found, place: model.searchRequest.trimmedPlace, filteredOut: !found.listings.isEmpty)
            EmptyPanel(
                image: "house.webp",
                title: empty.title,
                message: empty.message,
                actionLabel: found.listings.isEmpty ? "Clear search" : "Clear filters"
            ) {
                if found.listings.isEmpty { model.clearSearch() } else { model.filters = StayFilters() }
            }
            if !found.suggestions.isEmpty { suggestedPlaces(found.suggestions) }
        } else if matches.isEmpty {
            EmptyPanel(image: "house.webp", title: "No stays match", actionLabel: "Clear search") {
                model.clearSearch()
            }
        } else {
            ForEach(matches) { listing in
                BGListingCard(
                    style: .raised,
                    title: listing.title,
                    images: listing.cardPhotoURLs,
                    meta: "\(listing.place) · \(listing.bedsLabel)",
                    rating: listing.rating?.average,
                    reviewCount: listing.rating?.count ?? 0,
                    isNew: listing.isNew,
                    price: listing.price.map { Money.format(cents: $0.nightlyCents) },
                    discount: discounts.label(for: listing.id),
                    badge: listing.badge,
                    isFavorite: wishlists.isSaved(listing.id),
                    onFavoriteToggle: { save(listing) },
                    action: { open(listing) }
                )
                .padding(.horizontal, 8)
            }
        }
    }

    private func suggestedPlaces(_ places: [DestinationSuggestion]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(places) { place in
                Button { model.query = place.name } label: {
                    HStack {
                        Text(place.title).font(BGFont.sans(16, weight: .medium))
                        Spacer()
                        Text(place.staysLabel).font(BGFont.sans(14)).foregroundStyle(BGColor.ink2)
                    }
                    .foregroundStyle(BGColor.ink)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(BGPressStyle())
            }
        }
    }

    private func save(_ listing: Listing) {
        wishlists.toggleSave(listing, signedIn: session.user != nil) { asksSignIn = true }
    }
}
