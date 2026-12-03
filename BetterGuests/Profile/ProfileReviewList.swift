import BetterGuestsUI
import SwiftUI

struct ProfileReviewList: View {
    let reviews: [PublicProfile.Reviews.Review]

    var body: some View {
        VStack(alignment: .leading, spacing: BGSpace.card) {
            ForEach(reviews) { review in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        BGAvatar(name: review.authorName, size: .sm)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(review.authorName).font(BGFont.sans(15, weight: .semibold))
                            Text("\(String(repeating: "★", count: review.rating)) · \(Dates.monthYear(review.createdAt))")
                                .font(BGFont.sans(13))
                                .foregroundStyle(BGColor.ink2)
                                .accessibilityLabel(Text("Rated \(review.rating) out of 5, \(Dates.monthYear(review.createdAt))"))
                        }
                    }
                    Text(review.comment).font(BGFont.sans(15))
                }
                .foregroundStyle(BGColor.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
