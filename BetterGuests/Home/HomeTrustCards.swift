import BetterGuestsUI
import SwiftUI

struct HomeTrustCards: View {
    @State private var guide: Guide?

    private static let gutter: CGFloat = 16
    private static let cards = [
        (art: "trust-verified-shield.png", title: "One ID check, good for a year", action: "ID verification", guide: Guide.verification),
        (art: "trust-cash-stack.webp", title: "Cash back at checkout", action: "How cashback works", guide: Guide.cashback),
        (art: "trust-scales.webp", title: "Photo review", action: "How photo review works", guide: Guide.disputes),
    ]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 20) {
                ForEach(Self.cards, id: \.title) { card in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(card.title)
                                .font(BGFont.sans(17))
                                .foregroundStyle(BGColor.ink)
                                .accessibilityAddTraits(.isHeader)
                            Spacer(minLength: 0)
                            BGButton(LocalizedStringKey(card.action), variant: .secondary, size: .sm) { guide = card.guide }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(uiImage: .bundled(card.art))
                            .resizable()
                            .scaledToFit()
                            .frame(width: 64, height: 64)
                            .accessibilityHidden(true)
                    }
                    .padding(16)
                    .containerRelativeFrame(.horizontal) { width, _ in min(width * 0.86, 420) }
                    .frame(maxHeight: .infinity)
                    .liftedCard(radius: BGRadius.card)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .scrollTargetLayout()
            .padding(.vertical, 24)
        }
        .scrollTargetBehavior(.viewAligned)
        .contentMargins(.horizontal, Self.gutter, for: .scrollContent)
        .scrollIndicators(.hidden)
        .padding(.vertical, -24)
        .sheet(item: $guide) { GuideSheet(guide: $0) }
        .onAppear {
            if let wanted = LaunchOptions.string("guide") {
                guide = Self.cards.map(\.guide).first { $0.id == wanted }
            }
        }
    }
}
