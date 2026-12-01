import BetterGuestsUI
import SwiftUI
import UIKit

struct MoneyBackCard: View {
    let listing: Listing
    var stayTotalCents: Int?
    let show: (ListingSheet) -> Void

    @State private var rain = 0

    private var total: String {
        let limit = listing.moneyBackLimitCents(stayTotalCents: stayTotalCents)
        let offered = listing.offeredBackCents
        return Money.format(cents: offered > 0 ? min(limit, offered) : limit)
    }

    private var paysCleaningFee: Bool { listing.cleaningFeeCents > 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            Text(paysCleaningFee ? "Get your \(total) cleaning fee back" : "Earn up to \(total) back")
                .font(BGFont.sans(22, weight: .medium, relativeTo: .title2))
                .tracking(-0.66)
                .accessibilityAddTraits(.isHeader)
            Text(paysCleaningFee
                ? "Included in your price. Each chore photo refunds its share. Your host keeps the share for missing or rejected photos."
                : "Optional. Each finished bundle goes back to your card, up to 25% of what you pay.")
                .font(BGFont.sans(14))
                .foregroundStyle(BGColor.ink2)
            if let note = listing.moneyBackCapNote(stayTotalCents: stayTotalCents) {
                Text(note).font(BGFont.sans(14)).foregroundStyle(BGColor.ink2)
            }
            ForEach((listing.cashBack ?? []).prefix(1), id: \.key) { group in room(group) }
            BGButton("Show more", variant: .secondary, size: .md, fullWidth: true) { show(.moneyBack) }
        }
        .padding(BGSpace.control)
        .background(BGColor.card, in: shape)
        .overlay { shape.strokeBorder(BGColor.hairline, lineWidth: 1) }
        .contentShape(shape)
        .onTapGesture { rain += 1 }
        .celebration(.cardMoneyRain, trigger: rain)
        .clipShape(shape)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous)
    }

    private func room(_ group: Listing.CashBack) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(group.label).font(BGFont.sans(15, weight: .semibold))
                Spacer()
                Text("+\(Money.format(cents: group.amountCents))")
                    .font(BGFont.sans(15, weight: .semibold))
                    .foregroundStyle(BGColor.verifiedInk)
            }
            ForEach(group.chores ?? [], id: \.self) { chore in
                HStack(spacing: 12) {
                    Image(uiImage: UIImage.bundled(ChoreArt.file(chore, group: group.key)))
                        .resizable()
                        .scaledToFit()
                        .frame(width: 56, height: 56)
                        .accessibilityHidden(true)
                    Text(chore).font(BGFont.sans(14))
                }
                .padding(.top, 8)
            }
        }
    }
}

enum ChoreArt {
    private static let byChore = [
        "Run the dishwasher": "task-dishwasher",
        "Empty the fridge": "task-fridge",
        "Wipe the counters": "task-wipe-counters",
        "Strip the beds": "task-strip-bed",
        "Towels in the hamper": "task-towel-hamper",
        "Take out the trash": "task-take-out-trash",
        "Lights off, thermostat 72°": "task-thermostat",
    ]

    private static let byGroup = ["beds_towels": "task-strip-bed", "lock_up": "task-take-out-trash"]

    static func file(_ chore: String, group: String) -> String {
        "chore-\(byChore[chore] ?? byGroup[group] ?? "kitchen").png"
    }
}
