import BetterGuestsUI
import SwiftUI

struct ReserveBar: View {
    let listing: Listing
    let dates: DateSelection
    let quote: Loadable<Quote>
    let editDates: () -> Void
    let reserve: () -> Void

    var body: some View {
        HStack(spacing: BGSpace.control) {
            Button(action: editDates) {
                VStack(alignment: .leading, spacing: 2) { summary }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(BGPressStyle())
            .accessibilityHint(Text("Changes your dates"))
            BGButton("Request to book", variant: .accent, size: .md, action: reserve)
                .fixedSize()
        }
        .foregroundStyle(BGColor.ink)
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 4)
        .background(BGColor.ground.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { BGColor.hairline.frame(height: 1) }
    }

    @ViewBuilder
    private var summary: some View {
        if dates.nights > 0, listing.price != nil {
            switch quote {
            case .loading:
                BGSkeleton(width: 88, height: 18, radius: 6)
            case .ready(let quote):
                Text(Money.format(cents: quote.totalCents)).font(BGFont.sans(16, weight: .semibold)).monospacedDigit()
            case .failed:
                nightly
            }
            muted("for \(StayLine.count(dates.nights)) · \(dates.summary)")
            if case .ready(let quote) = quote, let discount = quote.discount {
                muted("\(discount.line) \(discount.amount)")
            }
        } else {
            if listing.price != nil { nightly }
            muted(dates.nights > 0 ? dates.summary : "Add dates")
        }
    }

    private var nightly: some View {
        let price = Money.wholeDollars(cents: listing.price?.nightlyCents ?? 0)
        return (Text(price).font(BGFont.sans(16, weight: .semibold)) + Text(" night"))
            .font(BGFont.sans(16))
    }

    private func muted(_ text: String) -> some View {
        Text(text).font(BGFont.sans(14)).foregroundStyle(BGColor.ink2)
    }
}
