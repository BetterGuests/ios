import BetterGuestsUI
import SwiftUI

struct Laurel: View {
    enum Side: String { case left, right }

    let side: Side
    var height: CGFloat = 56

    var body: some View {
        Image(uiImage: .bundled("laurel-\(side.rawValue).webp"))
            .resizable()
            .scaledToFit()
            .frame(width: height * 240 / 365, height: height)
            .accessibilityHidden(true)
    }
}

struct RatingSummaryView: View {
    let average: Double
    let count: Int
    let badge: String?
    let reviews: ListingReviews

    private static let columns = 3

    var body: some View {
        VStack(spacing: 28) {
            VStack(spacing: 8) {
                HStack(spacing: 20) {
                    Laurel(side: .left, height: 112)
                    Text(ListingDetails.oneDecimal(average))
                        .font(BGFont.serif(76))
                        .tracking(BGFont.serifTracking(76))
                        .monospacedDigit()
                    Laurel(side: .right, height: 112)
                }
                Text(badge ?? "Guest rating").font(BGFont.sans(20, weight: .semibold))
                Text("\(count) \(count == 1 ? "review" : "reviews")")
                    .font(BGFont.sans(16))
                    .foregroundStyle(BGColor.ink2)
            }
            .accessibilityElement(children: .combine)
            if !spread.isEmpty || !rated.isEmpty {
                VStack(spacing: 28) {
                    if !spread.isEmpty { spreadBars }
                    if !rated.isEmpty { categories }
                    BGDivider()
                }
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    private var spread: [RatingShare] {
        RatingShare.spread(reviews.reviews ?? [], totalCount: count)
    }

    private var rated: [CategoryRating] {
        CategoryRating.rated(reviews.categories)
    }

    private var spreadBars: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Overall rating").font(BGFont.sans(14, weight: .medium))
            ForEach(spread) { row in
                HStack(spacing: 8) {
                    Text("\(row.stars)").font(BGFont.sans(11)).foregroundStyle(BGColor.ink2)
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(BGColor.clear)
                            Capsule().fill(BGColor.ink).frame(width: proxy.size.width * row.share)
                        }
                    }
                    .frame(height: 4)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("\(row.stars) stars: \(Int((row.share * 100).rounded()))%"))
            }
        }
        .frame(maxWidth: 320, alignment: .leading)
    }

    private var categories: some View {
        let rows = stride(from: 0, to: rated.count, by: Self.columns).map {
            Array(rated[$0..<min($0 + Self.columns, rated.count)])
        }
        return VStack(spacing: 24) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .top, spacing: 0) {
                    ForEach(0..<Self.columns, id: \.self) { index in
                        if index < row.count {
                            category(row[index])
                                .overlay(alignment: .leading) {
                                    if index > 0 { BGColor.hairline.frame(width: 1) }
                                }
                        } else {
                            Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                        }
                    }
                }
            }
        }
    }

    private func category(_ rating: CategoryRating) -> some View {
        VStack(spacing: 6) {
            Text(rating.id).font(BGFont.sans(13, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
            Text(rating.value.formatted(.number.precision(.fractionLength(1)))).font(BGFont.sans(13, weight: .semibold))
            Image(systemName: rating.symbol)
                .font(.system(size: 24, weight: .light))
                .frame(height: 30)
                .padding(.top, 10)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

struct ReviewSummaryCard: View {
    let reply: ReviewSummaryReply

    var body: some View {
        if let text = reply.summary?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(reply.label).font(BGFont.sans(12, weight: .semibold)).foregroundStyle(BGColor.ink2)
                    Spacer(minLength: 0)
                    if let updated = reply.updatedLabel {
                        Text(updated).font(BGFont.sans(12)).monospacedDigit().foregroundStyle(BGColor.ink3)
                    }
                }
                Text(text).font(BGFont.sans(14)).lineSpacing(3)
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(BGColor.sunken, in: shape)
            .overlay { shape.strokeBorder(BGColor.hairline, lineWidth: 1) }
            .accessibilityElement(children: .combine)
        }
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous)
    }
}

struct ReviewCard: View {
    let review: ListingReviews.Review
    var more: (() -> Void)?

    @State private var isClipped = false

    private static let clippedLines = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                BGAvatar(name: review.authorName ?? "Guest", size: .sm)
                VStack(alignment: .leading, spacing: 2) {
                    Text(review.authorName ?? "Guest").font(BGFont.sans(15, weight: .semibold))
                    if let month { Text(month).font(BGFont.sans(13)).foregroundStyle(BGColor.ink3) }
                }
            }
            stars
            if let comment = review.comment, !comment.isEmpty { text(comment) }
        }
        .foregroundStyle(BGColor.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var stars: some View {
        let filled = Int(review.rating.rounded())
        return HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { position in
                Image(systemName: position <= filled ? "star.fill" : "star")
                    .font(.system(size: 12))
                    .foregroundStyle(position <= filled ? BGColor.ink : BGColor.ink3)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(filled) out of 5 stars"))
    }

    @ViewBuilder
    private func text(_ comment: String) -> some View {
        let body = Text(comment).font(BGFont.sans(16))
        if let more {
            body
                .lineLimit(Self.clippedLines)
                .background {
                    ViewThatFits(in: .vertical) {
                        body.hidden()
                        Color.clear.onAppear { isClipped = true }
                    }
                }
            if isClipped {
                Button(action: more) {
                    Text("Show more").font(BGFont.sans(15, weight: .medium)).underline().frame(minHeight: 44)
                }
                .buttonStyle(BGPressStyle())
            }
        } else {
            body
        }
    }

    private var month: String? {
        guard let created = review.createdAt, let date = ISO8601DateFormatter.flexible(created) else { return nil }
        return date.formatted(.dateTime.month(.wide).year())
    }
}
