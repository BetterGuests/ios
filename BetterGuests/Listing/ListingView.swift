import BetterGuestsUI
import SwiftUI

struct ListingView: View {
    let client: APIClient
    var guests = GuestCounts()
    var messageHost: (() async -> Void)?

    @State private var isMessaging = false
    @Environment(SessionStore.self) private var session
    @State private var listing: Listing
    @State private var reviews = ListingReviews.empty
    @State private var reviewsFailed = false
    @State private var slide: Int? = 0
    @State private var sheet: ListingSheet?
    @State private var asksSignIn = false
    @State private var reportsListing = false
    @State private var isPastGallery = false
    @State private var summary: ReviewSummaryReply?
    @State private var selection: DateSelection
    @State private var booked: [BookedRange] = []
    @State private var quoteReply: (dates: StayDates, quote: Quote?)?
    @State private var cover: ListingCover?
    @State private var page: SitePage?
    @State private var editsDates = LaunchOptions.flag("editdates")
    @Environment(\.dismiss) private var dismiss

    private static let espresso = Color(red: 31 / 255, green: 27 / 255, blue: 22 / 255)
    private static let sheetOverlap: CGFloat = 48
    private static let barClearance: CGFloat = 120
    private static let scrollSpace = "listing"
    private static let anchor = LaunchOptions.string("scroll").flatMap(ListingSection.init(rawValue:))

    @State private var books = LaunchOptions.flag("book")

    init(
        listing: Listing,
        client: APIClient,
        dates: DateSelection = DateSelection(),
        guests: GuestCounts = GuestCounts(),
        messageHost: (() async -> Void)? = nil
    ) {
        self._listing = State(initialValue: listing)
        self._selection = State(initialValue: dates)
        self.client = client
        self.guests = guests
        self.messageHost = messageHost
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    gallery
                        .background(galleryTracker)
                    ListingDetails(
                        listing: listing,
                        reviews: reviews,
                        reviewsFailed: reviewsFailed,
                        summary: summary,
                        isRareFind: RareFind.applies(to: booked),
                        stayTotalCents: stayTotalCents,
                        showsMessageHost: messageHost != nil,
                        isMessaging: isMessaging,
                        actions: actions
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, 32)
                    .padding(.bottom, 24)
                    .background(
                        BGColor.ground,
                        in: UnevenRoundedRectangle(topLeadingRadius: BGRadius.sheet, topTrailingRadius: BGRadius.sheet)
                    )
                    .padding(.top, -Self.sheetOverlap)
                }
            }
            .scrollIndicators(.hidden)
            .coordinateSpace(name: Self.scrollSpace)
            .onPreferenceChange(GalleryBottomKey.self) { isPastGallery = $0 < Self.barClearance }
            .ignoresSafeArea(edges: .top)
            .task {
                guard let anchor = Self.anchor else { return }
                try? await Task.sleep(for: .milliseconds(600))
                proxy.scrollTo(anchor, anchor: .top)
            }
        }
        .background(BGColor.ground)
        .overlay(alignment: .top) { floatingActions }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ReserveBar(
                listing: listing,
                dates: selection,
                quote: quote,
                editDates: { editsDates = true },
                reserve: reserve
            )
        }
        .toolbar(.hidden, for: .navigationBar)
        .toolbarColorScheme(isPastGallery ? nil : .dark, for: .navigationBar)
        .sheet(item: $sheet) { ListingSheetView(sheet: $0, listing: listing, reviews: reviews) }
        .signInNotice(isPresented: $asksSignIn)
        .sheet(isPresented: $reportsListing) {
            ReportSheet(
                subject: .listing(id: listing.id),
                api: MemberAPI(client: client, session: session.provider),
                close: { reportsListing = false }
            )
        }
        .fullScreenCover(isPresented: $books) {
            BookingView(listing: listing, client: client, dates: selection, guests: guests)
        }
        .sheet(isPresented: $editsDates) {
            DatesSheet(selection: $selection, booked: booked, minimumNights: listing.minimumNights ?? 1)
        }
        .sheet(item: $page) { SitePageView(page: $0) }
        .fullScreenCover(item: $cover) { coverView($0) }
        .task { await load() }
        .task { await loadAvailability() }
        .task { await loadSummary() }
        .task(id: stayDates) { await loadQuote() }
        .onAppear(perform: openLaunchCover)
    }

    private var actions: ListingActions {
        ListingActions(
            show: { sheet = $0 },
            openBedroom: { room in cover = room.photoIndex.map { .photo($0) } ?? .tour },
            openMap: { cover = .map },
            openPage: { page = $0 },
            messageHost: startConversation
        )
    }

    @ViewBuilder
    private func coverView(_ cover: ListingCover) -> some View {
        switch cover {
        case .tour:
            PhotoTourView(urls: listing.photoURLs, name: listing.title)
        case .photo(let index):
            PhotoViewer(urls: listing.photoURLs, name: listing.title, start: index)
        case .map:
            if let home = listing.coordinate {
                StayMapView(listing: listing, home: home, client: client)
            }
        }
    }

    private func openLaunchCover() {
        if LaunchOptions.flag("tour") { cover = .tour }
        if LaunchOptions.flag("staymap") { cover = .map }
        if let wanted = LaunchOptions.string("listingsheet") { sheet = ListingSheet(rawValue: wanted) }
    }

    private var stayDates: StayDates? {
        guard let start = selection.start, let end = selection.end, selection.nights > 0 else { return nil }
        return StayDates(startsOn: start.iso, endsOn: end.iso)
    }

    private var quote: Loadable<Quote> {
        guard let quoteReply, quoteReply.dates == stayDates else { return .loading }
        return quoteReply.quote.map { .ready($0) } ?? .failed
    }

    private var stayTotalCents: Int? {
        guard selection.nights > 0 else { return nil }
        if case .ready(let quote) = quote { return quote.stayCents }
        return listing.price.map { $0.nightlyCents * selection.nights }
    }

    private func startConversation() {
        guard let messageHost, !isMessaging else { return }
        if session.user == nil {
            if ClerkSetup.isEnabled {
                session.requestSignIn()
            } else {
                asksSignIn = true
            }
            return
        }
        isMessaging = true
        Task {
            await messageHost()
            isMessaging = false
        }
    }

    private func reserve() {
        if stayDates == nil {
            editsDates = true
        } else {
            books = true
        }
    }

    private func loadAvailability() async {
        let loaded = try? await client.bookedDates(listingID: listing.id)
        guard !Task.isCancelled else { return }
        booked = loaded ?? []
        selection = selection.orFirstOpenStay(booked: booked, minimumNights: listing.minimumNights ?? 1)
    }

    private func loadSummary() async {
        summary = try? await client.reviewSummary(listingID: listing.id)
    }

    private func loadQuote() async {
        guard let wanted = stayDates else { return }
        let loaded = try? await client.quote(listingID: listing.id, dates: wanted)
        guard !Task.isCancelled else { return }
        quoteReply = (wanted, loaded)
    }

    private func load() async {
        if let fresh = try? await client.listing(id: listing.id) { listing = fresh }
        do {
            reviews = try await client.reviews(listingID: listing.id)
            reviewsFailed = false
        } catch {
            reviewsFailed = (listing.rating?.count ?? 0) > 0
        }
    }

    private var galleryTracker: some View {
        GeometryReader { proxy in
            Color.clear.preference(key: GalleryBottomKey.self, value: proxy.frame(in: .named(Self.scrollSpace)).maxY)
        }
    }

    private var gallery: some View {
        let photos = listing.photoURLs
        return Color.clear
            .aspectRatio(4 / 3, contentMode: .fit)
            .overlay { PhotoPager(urls: photos, slide: $slide) { cover = .tour } }
            .overlay(alignment: .bottomTrailing) {
                if !photos.isEmpty {
                    Text("\((slide ?? 0) + 1) / \(photos.count)")
                        .font(BGFont.sans(13, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.black.opacity(0.65), in: Capsule())
                        .padding(.trailing, 16)
                        .padding(.bottom, 64)
                }
            }
            .overlay(alignment: .top) {
                LinearGradient(colors: [Self.espresso, Self.espresso.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 120)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }

    private var floatingActions: some View {
        HStack(spacing: 8) {
            round("chevron.left", label: "Back") { dismiss() }
            Spacer()
            if let url = ShareLinkTarget.url(for: listing) {
                ShareLink(item: url) { roundLabel("square.and.arrow.up") }
                    .accessibilityLabel(Text("Share"))
            }
            round("bookmark", label: "Save") { asksSignIn = true }
            if messageHost != nil {
                Menu {
                    Button("Report this listing", systemImage: "flag") {
                        if session.user == nil { asksSignIn = true } else { reportsListing = true }
                    }
                } label: { roundLabel("ellipsis") }
                    .accessibilityLabel(Text("More options"))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background {
            if isPastGallery {
                BGColor.ground
                    .overlay(alignment: .bottom) { BGColor.hairline.frame(height: 1) }
                    .ignoresSafeArea(edges: .top)
            }
        }
        .animation(BGMotion.hover, value: isPastGallery)
    }

    private func round(_ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) { roundLabel(symbol) }
            .buttonStyle(BGPressStyle())
            .accessibilityLabel(Text(label))
    }

    private func roundLabel(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(isPastGallery ? BGColor.ink : .white)
            .frame(width: 44, height: 44)
            .background(isPastGallery ? BGColor.card : .black.opacity(0.4), in: Circle())
            .overlay { Circle().strokeBorder(isPastGallery ? BGColor.hairline : .white.opacity(0.18), lineWidth: 1) }
    }
}

enum ShareLinkTarget {
    static func url(for listing: Listing) -> URL? {
        URL(string: "https://better-guests.com/stays/\(listing.id)")
    }
}

struct PhotoPager: View {
    let urls: [URL]
    @Binding var slide: Int?
    var open: () -> Void = {}

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Array(urls.enumerated()), id: \.offset) { index, url in
                    Color.clear
                        .overlay {
                            AsyncImage(url: url) { phase in
                                if let image = phase.image {
                                    image.resizable().scaledToFill()
                                } else {
                                    BGSkeleton(height: nil, radius: 0)
                                }
                            }
                        }
                        .containerRelativeFrame([.horizontal, .vertical])
                        .clipped()
                        .contentShape(Rectangle())
                        .onTapGesture(perform: open)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityLabel(Text("Open photo \(index + 1) of \(urls.count)"))
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $slide)
        .scrollIndicators(.hidden)
        .background(BGColor.sunken)
    }
}

private enum ListingCover: Identifiable {
    case tour
    case photo(Int)
    case map

    var id: String {
        switch self {
        case .tour: "tour"
        case .photo(let index): "photo-\(index)"
        case .map: "map"
        }
    }
}

private struct GalleryBottomKey: PreferenceKey {
    static let defaultValue: CGFloat = .greatestFiniteMagnitude

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = min(value, nextValue())
    }
}
