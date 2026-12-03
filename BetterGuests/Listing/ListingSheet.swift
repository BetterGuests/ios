import BetterGuestsUI
import SwiftUI

enum ListingSheet: String, Identifiable {
    case about, amenities, reviews, rules

    var id: String { rawValue }

    var title: String {
        switch self {
        case .about: "About this place"
        case .amenities: "What this place offers"
        case .reviews: "Reviews"
        case .rules: "House rules"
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
            DividedList(listing.amenityLabels, id: \.self) { label in
                HStack(spacing: BGSpace.control) {
                    AmenityIcon(label: label)
                    Text(label).font(BGFont.sans(16))
                }
            }
        case .reviews:
            VStack(alignment: .leading, spacing: 32) {
                ForEach(reviews.reviews ?? []) { ReviewCard(review: $0) }
            }
        case .rules:
            DividedList(HouseRules.lines(for: listing), id: \.text) { Bullet(symbol: $0.symbol, text: $0.text) }
        }
    }
}

struct DividedList<Item, ID: Hashable, Row: View>: View {
    private let items: [Item]
    private let id: KeyPath<Item, ID>
    private let row: (Item) -> Row

    init(_ items: [Item], id: KeyPath<Item, ID>, @ViewBuilder row: @escaping (Item) -> Row) {
        self.items = items
        self.id = id
        self.row = row
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                if index > 0 { BGDivider() }
                row(item)
                    .id(item[keyPath: id])
                    .padding(.vertical, 18)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
