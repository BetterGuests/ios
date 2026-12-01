import BetterGuestsUI
import SwiftUI

enum ListingSection: String {
    case highlights, money, about, amenities, reviews, know
}

struct ListingDetails: View {
    let listing: Listing
    let reviews: ListingReviews
    let reviewsFailed: Bool
    let show: (ListingSheet) -> Void

    private static let visibleAmenities = 10
    private static let visibleReviews = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            overview
            highlights.id(ListingSection.highlights)
            divider
            host
            divider
            if listing.earnsMoneyBack {
                MoneyBackCard(listing: listing, show: show).id(ListingSection.money)
            }
            houseRules
            divider
            about.id(ListingSection.about)
            divider
            section("Where you’ll sleep") { muted(listing.bedsLabel) }
            divider
            amenities.id(ListingSection.amenities)
            divider
            reviewList.id(ListingSection.reviews)
            divider
            section("Where you’ll be") {
                Text(listing.place).font(BGFont.sans(16))
                muted("The exact address shows on your trip once your booking is confirmed.")
            }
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
                Text(badge).font(BGFont.serif(18)).frame(maxWidth: .infinity)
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

    private var highlights: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let top = listing.topPercent, top > 0 {
                highlight("trophy", "Top \(top)% of stays", "Ranked by guest ratings on Better Guests.")
            }
            highlight(title: "Verified host", detail: "Identity checked by Better Guests.") {
                BGVerifiedStamp(size: 28)
            }
            ForEach(AmenityStyle.highlights(listing.amenityLabels), id: \.self) { label in
                highlight(AmenityStyle.symbol(label), label, "Listed by your host.")
            }
        }
    }

    private func highlight(_ symbol: String, _ title: String, _ detail: String) -> some View {
        highlight(title: title, detail: detail) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(BGColor.ink)
        }
    }

    private func highlight<Mark: View>(title: String, detail: String, @ViewBuilder mark: () -> Mark) -> some View {
        HStack(alignment: .top, spacing: 16) {
            mark()
                .frame(width: 40)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(BGFont.sans(15, weight: .semibold))
                muted(detail)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var host: some View {
        HStack(spacing: 14) {
            BGAvatar(name: listing.host, url: PhotoLink.url(listing.hostAvatarUrl))
            VStack(alignment: .leading, spacing: 2) {
                Text("Hosted by \(listing.host)").font(BGFont.sans(15, weight: .semibold))
                if let year = listing.hostingSince { muted("Hosting since \(year)") }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var houseRules: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            heading("House rules")
            ForEach(HouseRules.lines(for: listing).prefix(4), id: \.text) { rule in
                bullet(rule.symbol, rule.text)
            }
            BGButton("Show more", variant: .secondary, size: .md, fullWidth: true) { show(.rules) }
        }
        .padding(BGSpace.control)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BGColor.card, in: RoundedRectangle(cornerRadius: BGRadius.actionCard, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: BGRadius.actionCard, style: .continuous).strokeBorder(BGColor.hairline, lineWidth: 1)
        }
    }

    private var about: some View {
        section("About this place") {
            Text(listing.paragraphs.first ?? listing.summary ?? "")
                .font(BGFont.sans(16))
                .lineLimit(6)
            BGButton("Show more", variant: .secondary, size: .md, fullWidth: true) { show(.about) }
        }
    }

    private var amenities: some View {
        let all = listing.amenityLabels
        return section("What this place offers") {
            ForEach(all.prefix(Self.visibleAmenities), id: \.self) { label in
                bullet(AmenityStyle.symbol(label), label)
            }
            if !all.isEmpty {
                BGButton(
                    "Show all \(all.count) \(all.count == 1 ? "amenity" : "amenities")",
                    variant: .secondary, size: .md, fullWidth: true
                ) { show(.amenities) }
            }
        }
    }

    private var reviewList: some View {
        let loaded = reviews.reviews ?? []
        let rating = listing.rating
        let title = rating.map { "★ \(Self.oneDecimal($0.average)) · \($0.count) \($0.count == 1 ? "review" : "reviews")" }
        return section(title ?? "Reviews") {
            ForEach(loaded.prefix(Self.visibleReviews)) { ReviewCard(review: $0) }
            if loaded.count > Self.visibleReviews {
                BGButton("Show all \(loaded.count) reviews", variant: .secondary, size: .md, fullWidth: true) {
                    show(.reviews)
                }
            } else if loaded.isEmpty {
                muted(reviewsFailed
                    ? "Reviews didn’t load. Go back and open this stay again."
                    : "No reviews yet. They show up here after a guest’s stay.")
            }
        }
    }

    private var thingsToKnow: some View {
        section("Things to know") {
            Text("Safety and access").font(BGFont.sans(15, weight: .semibold))
            bullet("person.text.rectangle", "ID required for guests")
            ForEach(HouseRules.safetyFacts(listing.amenityLabels), id: \.self) { bullet("checkmark", $0) }
        }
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
            .font(BGFont.sans(20, weight: .medium, relativeTo: .title3))
            .tracking(-0.5)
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

struct ReviewCard: View {
    let review: ListingReviews.Review

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                BGAvatar(name: review.authorName ?? "Guest", size: .sm)
                VStack(alignment: .leading, spacing: 2) {
                    Text(review.authorName ?? "Guest").font(BGFont.sans(15, weight: .semibold))
                    Text(subtitle).font(BGFont.sans(13)).foregroundStyle(BGColor.ink2)
                }
            }
            if let comment = review.comment, !comment.isEmpty {
                Text(comment).font(BGFont.sans(15))
            }
        }
        .foregroundStyle(BGColor.ink)
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        let stars = "★ \(ListingDetails.oneDecimal(review.rating))"
        guard let created = review.createdAt, let date = ISO8601DateFormatter.flexible(created) else { return stars }
        return "\(stars) · \(date.formatted(.dateTime.month(.wide).year()))"
    }
}
