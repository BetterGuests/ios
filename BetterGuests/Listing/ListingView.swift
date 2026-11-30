import BetterGuestsUI
import SwiftUI

struct ListingView: View {
    let client: APIClient
    var dates = DateSelection()
    var guests = GuestCounts()

    @State private var listing: Listing
    @State private var reviews = ListingReviews.empty
    @State private var reviewsFailed = false
    @State private var slide: Int? = 0
    @State private var sheet: ListingSheet?
    @State private var asksSignIn = false
    @State private var isPastGallery = false
    @Environment(\.dismiss) private var dismiss

    private static let espresso = Color(red: 31 / 255, green: 27 / 255, blue: 22 / 255)
    private static let sheetOverlap: CGFloat = 48
    private static let barClearance: CGFloat = 120
    private static let scrollSpace = "listing"
    private static let anchor = LaunchOptions.string("scroll").flatMap(ListingSection.init(rawValue:))

    @State private var books = LaunchOptions.flag("book")

    init(listing: Listing, client: APIClient, dates: DateSelection = DateSelection(), guests: GuestCounts = GuestCounts()) {
        self._listing = State(initialValue: listing)
        self.client = client
        self.dates = dates
        self.guests = guests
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
                        show: { sheet = $0 }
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
        .safeAreaInset(edge: .bottom, spacing: 0) { reserveBar }
        .toolbar(.hidden, for: .navigationBar)
        .toolbarColorScheme(isPastGallery ? nil : .dark, for: .navigationBar)
        .sheet(item: $sheet) { ListingSheetView(sheet: $0, listing: listing, reviews: reviews) }
        .signInNotice(isPresented: $asksSignIn)
        .fullScreenCover(isPresented: $books) {
            BookingView(listing: listing, client: client, dates: dates, guests: guests)
        }
        .task { await load() }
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
            .aspectRatio(8 / 7, contentMode: .fit)
            .overlay { PhotoPager(urls: photos, slide: $slide) }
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

    private var reserveBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let price = listing.price {
                (Text(Money.wholeDollars(cents: price.nightlyCents)).font(BGFont.sans(16, weight: .semibold))
                    + Text(nightSuffix))
                    .font(BGFont.sans(16))
                    .foregroundStyle(BGColor.ink)
            }
            if let start = dates.start {
                let note = CancellationNote(checkIn: start)
                Label("\(note.lead) \(note.strong)", systemImage: "checkmark")
                    .font(BGFont.sans(13))
                    .foregroundStyle(BGColor.ink2)
            }
            BGButton("Request to book", variant: .accent, size: .md, fullWidth: true) { books = true }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BGColor.ground.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { BGColor.hairline.frame(height: 1) }
    }

    private var nightSuffix: String {
        let fee = listing.cleaningFeeCents
        return fee > 0 ? " night + \(Money.format(cents: fee)) cleaning" : " night"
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
                        .accessibilityLabel(Text("Photo \(index + 1) of \(urls.count)"))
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

private struct GalleryBottomKey: PreferenceKey {
    static let defaultValue: CGFloat = .greatestFiniteMagnitude

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = min(value, nextValue())
    }
}
