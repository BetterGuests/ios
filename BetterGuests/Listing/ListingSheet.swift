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
        case .moneyBack:
            Text(moneyBackExplanation).font(BGFont.sans(16))
            ForEach(listing.cashBack ?? [], id: \.key) { MoneyBackRoom(group: $0) }
        }
    }

    private var moneyBackExplanation: String {
        listing.cleaningFeeCents > 0
            ? "Each chore photo refunds its share of your cleaning fee. Your host has 72 hours after checkout to reject a photo."
            : "Optional. Photograph every task in a bundle to get its amount back. Your host has 72 hours after checkout to reject a photo."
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

private struct MoneyBackRoom: View {
    let group: Listing.CashBack

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            HStack {
                Text(group.label).font(BGFont.sans(17, weight: .medium))
                Spacer()
                Text("+\(Money.format(cents: group.amountCents))")
                    .font(BGFont.sans(15, weight: .semibold))
                    .foregroundStyle(BGColor.verifiedInk)
            }
            LazyVGrid(columns: Self.columns, spacing: 12) {
                ForEach(group.chores ?? [], id: \.self) { chore in
                    VStack(spacing: 8) {
                        Image(uiImage: .bundled(ChoreArt.file(chore, group: group.key)))
                            .resizable()
                            .scaledToFit()
                            .frame(width: 80, height: 80)
                            .accessibilityHidden(true)
                        Text(chore).font(BGFont.sans(14, weight: .medium)).multilineTextAlignment(.center)
                    }
                    .padding(.vertical, 16)
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .background(BGColor.sunken, in: RoundedRectangle(cornerRadius: BGRadius.input, style: .continuous))
                }
            }
        }
        .padding(.top, BGSpace.control)
    }
}
