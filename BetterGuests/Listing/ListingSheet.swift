import BetterGuestsUI
import SwiftUI

enum ListingSheet: String, Identifiable {
    case about, amenities, reviews, rules, moneyBack

    var id: String { rawValue }

    var title: String {
        switch self {
        case .about: "About this place"
        case .amenities: "What this place offers"
        case .reviews: "Reviews"
        case .rules: "House rules"
        case .moneyBack: "How money back works"
        }
    }
}

struct ListingSheetView: View {
    let sheet: ListingSheet
    let listing: Listing
    let reviews: ListingReviews

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BGSpace.control) {
                BGTopBar(sheet.title, isHeading: true, onBack: { dismiss() }, isClose: true)
                content
            }
            .padding(BGSpace.card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(BGColor.ink)
        }
        .presentationBackground(BGColor.ground)
        .presentationCornerRadius(BGRadius.sheet)
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private var content: some View {
        switch sheet {
        case .about:
            ForEach(listing.paragraphs, id: \.self) { Text($0).font(BGFont.sans(16)) }
        case .amenities:
            ForEach(listing.amenityLabels, id: \.self) { Bullet(symbol: AmenityStyle.symbol($0), text: $0) }
        case .reviews:
            ForEach(reviews.reviews ?? []) { ReviewCard(review: $0) }
        case .rules:
            ForEach(HouseRules.lines(for: listing), id: \.text) { Bullet(symbol: $0.symbol, text: $0.text) }
        case .moneyBack:
            Text(moneyBackExplanation).font(BGFont.sans(16))
        }
    }

    private var moneyBackExplanation: String {
        listing.cleaningFeeCents > 0
            ? "Snap a photo of each chore, and its share of your cleaning fee goes back to your card. Your host has 72 hours after checkout to reject a photo."
            : "Do a bundle, snap a photo of each task, and its amount goes back to your card. Every task is optional. Your host has 72 hours after checkout to reject a photo."
    }
}
