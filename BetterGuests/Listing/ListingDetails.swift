import BetterGuestsUI
import SwiftUI

enum ListingSection: String {
    case highlights, host, money, about, sleep, amenities, reviews, location, meet, know
}

struct ListingActions {
    var show: (ListingSheet) -> Void
    var openBedroom: (Bedroom) -> Void
    var openMap: () -> Void
    var openPage: (SitePage) -> Void
    var messageHost: () -> Void
}

struct ListingDetails: View {
    let listing: Listing
    let reviews: ListingReviews
    let reviewsFailed: Bool
    let summary: ReviewSummaryReply?
    let isRareFind: Bool
    let stayTotalCents: Int?
    var showsMessageHost = true
    var isMessaging = false
    let actions: ListingActions

    private static let visibleAmenities = 10
    private static let visibleReviews = 6
    private static let badgeWidth: CGFloat = 148

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            overview
            if isRareFind { rareFind }
            highlights.id(ListingSection.highlights)
            divider
            host.id(ListingSection.host)
            divider
            VStack(spacing: BGSpace.control) {
                if listing.earnsMoneyBack {
                    MoneyBackCard(listing: listing, stayTotalCents: stayTotalCents, show: actions.show)
                }
                houseRules
            }
            .id(ListingSection.money)
            divider
            about.id(ListingSection.about)
            divider
            sleeping.id(ListingSection.sleep)
            divider
            amenities.id(ListingSection.amenities)
            divider
            reviewList.id(ListingSection.reviews)
            divider
            location.id(ListingSection.location)
            divider
            meetHost.id(ListingSection.meet)
            divider
            thingsToKnow.id(ListingSection.know)
        }
        .foregroundStyle(BGColor.ink)
    }

    private var divider: some View { BGDivider() }

    private var overview: some View {
        VStack(spacing: 6) {
            Text(listing.title)
                .font(BGFont.sans(30, weight: .medium, relativeTo: .title))
                .tracking(-1.2)
                .accessibilityAddTraits(.isHeader)
            Group {
                Text("\(listing.typeLabel) in \(listing.place)")
                Text(listing.factsLine)
            }
            .font(BGFont.sans(14))
            .foregroundStyle(BGColor.ink2)
            if let rating = listing.rating, rating.count > 0 { stats(rating) }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    private func stats(_ rating: Listing.Rating) -> some View {
        HStack(spacing: 0) {
            stat(Self.oneDecimal(rating.average), "★★★★★")
            if let badge = listing.badge {
                BGColor.hairline.frame(width: 1, height: 36)
                HStack(spacing: 2) {
                    Laurel(side: .left, height: 40)
                    Text(badge)
                        .font(BGFont.serif(22))
                        .tracking(BGFont.serifTracking(22))
                        .lineSpacing(-4)
                        .frame(maxWidth: 76)
                    Laurel(side: .right, height: 40)
                }
                .frame(width: Self.badgeWidth)
            }
            BGColor.hairline.frame(width: 1, height: 36)
            stat("\(rating.count)", rating.count == 1 ? "Review" : "Reviews")
        }
        .padding(.vertical, 14)
        .overlay(alignment: .top) { BGColor.hairline.frame(height: 1) }
        .overlay(alignment: .bottom) { BGColor.hairline.frame(height: 1) }
        .padding(.top, 18)
        .accessibilityElement(children: .combine)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 4) {
            Text(value).font(BGFont.sans(16, weight: .semibold))
            Text(label).font(BGFont.sans(11, weight: .medium))
        }
        .frame(maxWidth: .infinity)
    }

    static func oneDecimal(_ value: Double) -> String {
        min(5, value).formatted(.number.precision(.fractionLength(1)))
    }

    private var rareFind: some View {
        HStack(spacing: BGSpace.control) {
            Image(uiImage: .bundled("rare-find.webp"))
                .resizable()
                .scaledToFit()
                .frame(width: 34)
                .accessibilityHidden(true)
            (Text("Rare find! ").font(BGFont.sans(15, weight: .semibold))
                + Text("Most nights in the next two months are booked"))
                .font(BGFont.sans(15))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .listingPanel()
        .accessibilityElement(children: .combine)
    }

    private var highlights: some View {
        VStack(alignment: .leading, spacing: 24) {
            if let top = listing.topPercent, top > 0 {
                highlight("trophy", "Top \(top)% of stays")
            }
            ForEach(ReviewHighlight.earned(by: reviews)) { praise in
                highlight(praise.symbol, praise.title)
            }
            highlight(title: "Verified host") {
                BGVerifiedStamp(size: 26)
            }
            ForEach(AmenityHighlight.offered(by: listing.amenityLabels)) { amenity in
                highlight(title: amenity.label) {
                    Image(uiImage: .bundled(amenity.image))
                        .resizable()
                        .scaledToFit()
                        .frame(width: 44, height: 44)
                }
            }
        }
    }

    private func highlight(_ symbol: String, _ title: String) -> some View {
        highlight(title: title) {
            Image(systemName: symbol)
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(BGColor.ink)
        }
    }

    private func highlight<Mark: View>(title: String, @ViewBuilder mark: () -> Mark) -> some View {
        HStack(spacing: 20) {
            mark()
                .frame(width: 44)
                .accessibilityHidden(true)
            Text(title).font(BGFont.sans(16, weight: .semibold))
        }
        .accessibilityElement(children: .combine)
    }

    private var hostAvatar: URL? { PhotoLink.url(listing.hostAvatarUrl) }

    private var host: some View {
        HStack(spacing: BGSpace.control) {
            BGAvatar(name: listing.host, url: hostAvatar)
            VStack(alignment: .leading, spacing: 2) {
                Text("Hosted by \(listing.host)").font(BGFont.sans(17, weight: .medium))
                if let year = listing.hostingSince { muted("Hosting since \(year)") }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var houseRules: some View {
        VStack(alignment: .leading, spacing: BGSpace.card) {
            heading("House rules")
            ForEach(HouseRules.lines(for: listing).prefix(4), id: \.text) { rule in
                bullet(rule.symbol, rule.text)
            }
            BGButton("Show more", variant: .secondary, size: .md, fullWidth: true) { actions.show(.rules) }
        }
        .padding(BGSpace.control)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BGColor.card, in: RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous).strokeBorder(BGColor.hairline, lineWidth: 1)
        }
    }

    private var about: some View {
        section("About this place") {
            Text(listing.paragraphs.first ?? listing.summary ?? "")
                .font(BGFont.sans(17))
                .lineSpacing(5)
                .lineLimit(4)
            BGButton("Show more", variant: .secondary, size: .md, fullWidth: true) { actions.show(.about) }
        }
    }

    private var sleeping: some View {
        section("Where you’ll sleep") {
            muted(listing.bedsLabel)
            if (listing.bedrooms ?? 0) > 0 {
                BedroomRow(rooms: Bedroom.all(in: listing), open: actions.openBedroom)
            }
        }
    }

    private var amenities: some View {
        let all = listing.amenityLabels
        return section("What this place offers") {
            ForEach(all.prefix(Self.visibleAmenities), id: \.self) { label in
                HStack(spacing: BGSpace.control) {
                    AmenityIcon(label: label)
                    Text(label).font(BGFont.sans(16))
                }
            }
            if !all.isEmpty {
                BGButton(
                    "Show all \(all.count) \(all.count == 1 ? "amenity" : "amenities")",
                    variant: .secondary, size: .md, fullWidth: true
                ) { actions.show(.amenities) }
            }
        }
    }

    private var rated: Listing.Rating? {
        guard let rating = listing.rating, rating.count > 0 else { return nil }
        return rating
    }

    private var reviewList: some View {
        let loaded = reviews.reviews ?? []
        return VStack(alignment: .leading, spacing: 32) {
            if let rated {
                RatingSummaryView(average: rated.average, count: rated.count, badge: listing.badge, reviews: reviews)
            } else {
                heading("Reviews")
            }
            if let summary { ReviewSummaryCard(reply: summary) }
            ForEach(loaded.prefix(Self.visibleReviews)) { review in
                ReviewCard(review: review) { actions.show(.reviews) }
            }
            if loaded.count > Self.visibleReviews {
                BGButton("Show all \(loaded.count) reviews", variant: .secondary, size: .md, fullWidth: true) {
                    actions.show(.reviews)
                }
            } else if loaded.isEmpty {
                if rated == nil {
                    muted("No reviews yet")
                } else if reviewsFailed {
                    muted("Reviews didn’t load. Reopen this stay.")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var location: some View {
        section("Where you’ll be") {
            Text(listing.place).font(BGFont.sans(17))
            if let home = listing.coordinate {
                NearbyMapCard(listing: listing, home: home, open: actions.openMap)
            }
            muted("Exact address shows after booking.")
        }
    }

    private var meetHost: some View {
        section("Meet your host") {
            VStack(spacing: 12) {
                BGAvatar(name: listing.host, url: hostAvatar, size: .lg)
                Text(listing.host).font(BGFont.sans(20, weight: .medium))
                HStack(spacing: 6) {
                    BGVerifiedStamp(size: 16)
                    Text("Verified host").font(BGFont.sans(13, weight: .medium))
                }
                .foregroundStyle(BGColor.bubbleSent)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(BGColor.bubbleSent.opacity(0.12), in: Capsule())
            }
            .padding(32)
            .frame(maxWidth: .infinity)
            .listingPanel()
            .accessibilityElement(children: .combine)
            Text("Host details").font(BGFont.sans(16, weight: .semibold)).padding(.top, 8)
            if let year = listing.hostingSince { fact("calendar", "Hosting since \(year)") }
            fact("person.text.rectangle", "Identity checked by Better Guests")
            if showsMessageHost {
                BGButton("Message host", size: .md, isLoading: isMessaging, action: actions.messageHost)
                    .padding(.top, 8)
                muted("Keep payments on Better Guests.")
            }
        }
    }

    private var moneyBackTotal: String {
        Money.format(cents: listing.moneyBackLimitCents(stayTotalCents: stayTotalCents))
    }

    private var thingsToKnow: some View {
        section("Things to know") {
            Text("Safety and access").font(BGFont.sans(16, weight: .semibold))
            fact("person.text.rectangle", "ID required for guests")
            ForEach(HouseRules.safetyFacts(listing.amenityLabels), id: \.self) { fact("checkmark", $0) }
            if listing.earnsMoneyBack {
                let paysCleaningFee = listing.cleaningFeeCents > 0
                Text("Money back").font(BGFont.sans(16, weight: .semibold)).padding(.top, BGSpace.control)
                fact("dollarsign.circle", paysCleaningFee
                    ? "Get your \(moneyBackTotal) cleaning fee back"
                    : "Get up to \(moneyBackTotal) back")
                fact("checkmark", paysCleaningFee
                    ? "Your host keeps the share for a missed chore"
                    : "Optional, no penalty")
                fact("calendar", "Send photos within 24 hours of checkout")
                BGButton("Task policy", variant: .link, size: .md, systemImage: "doc.text") {
                    actions.openPage(.taskPolicy)
                }
                .padding(.leading, -4)
            }
        }
    }

    private func fact(_ symbol: String, _ text: String) -> some View {
        Bullet(symbol: symbol, text: text)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            heading(title)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(BGFont.sans(22, weight: .medium, relativeTo: .title2))
            .tracking(-0.66)
            .accessibilityAddTraits(.isHeader)
    }

    private func muted(_ text: String) -> some View {
        Text(text).font(BGFont.sans(14)).foregroundStyle(BGColor.ink2)
    }

    private func bullet(_ symbol: String, _ text: String) -> some View {
        Bullet(symbol: symbol, text: text)
    }
}

struct Bullet: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .light))
                .frame(width: 26)
                .accessibilityHidden(true)
            Text(text).font(BGFont.sans(15))
        }
    }
}

extension View {
    func listingPanel() -> some View {
        background {
            BGShadow.raised(
                RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous).fill(BGColor.card)
            )
        }
    }
}
