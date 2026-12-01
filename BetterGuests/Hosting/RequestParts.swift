import BetterGuestsUI
import SwiftUI

struct GuestReputation {
    var reviews: GuestReviews?
    var summary: GuestReviewSummary?
}

extension View {
    func loadsReputation(bookingID: String, api: MemberAPI, into reputation: Binding<GuestReputation>) -> some View {
        task(id: bookingID) {
            async let reviews = api.guestReviews(bookingID: bookingID)
            async let summary = api.guestReviewSummary(bookingID: bookingID)
            reputation.wrappedValue.reviews = try? await reviews
            reputation.wrappedValue.summary = try? await summary
        }
    }
}

struct GuestRatingLine: View {
    let reviews: GuestReviews
    let guestName: String

    @State private var isOpen = LaunchOptions.flag("guestreviews")

    var body: some View {
        if reviews.count == 0 {
            Text("No reviews from hosts yet")
                .font(BGFont.sans(13))
                .foregroundStyle(BGColor.ink3)
        } else {
            TapOnly({ isOpen = true }) { tap in
                Button(action: tap) {
                    Text(reviews.label)
                        .font(BGFont.sans(14))
                        .underline()
                        .foregroundStyle(BGColor.ink)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(BGPressStyle())
            }
            .padding(.vertical, -6)
            .sheet(isPresented: $isOpen) {
                GuestReviewsSheet(reviews: reviews.reviews ?? [], guestName: guestName) { isOpen = false }
            }
        }
    }
}

private struct GuestReviewsSheet: View {
    let reviews: [GuestReviews.Review]
    let guestName: String
    let close: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                HStack(alignment: .top, spacing: 12) {
                    BGCloseButton(action: close)
                    Text("What hosts say about \(guestName)")
                        .font(BGFont.sans(20, weight: .semibold, relativeTo: .title3))
                        .padding(.top, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                }
                ForEach(reviews) { review in card(review) }
            }
            .foregroundStyle(BGColor.ink)
            .padding(20)
        }
        .background(BGColor.ground)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func card(_ review: GuestReviews.Review) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                BGAvatar(name: review.authorName, size: .sm)
                VStack(alignment: .leading, spacing: 2) {
                    Text(review.authorName).font(BGFont.sans(15, weight: .semibold))
                    Text(Dates.monthYear(review.createdAt))
                        .font(BGFont.sans(13))
                        .foregroundStyle(BGColor.ink3)
                }
            }
            StarRow(rating: review.rating)
            Text(review.comment).font(BGFont.sans(16))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct StarRow: View {
    let rating: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { position in
                Image(systemName: position <= rating ? "star.fill" : "star")
                    .foregroundStyle(position <= rating ? BGColor.ink : BGColor.ink3)
            }
        }
        .font(.system(size: 13))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Rated \(rating) out of 5"))
    }
}

struct GuestSummaryCard: View {
    let summary: GuestReviewSummary
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    label
                    Spacer(minLength: 0)
                    updated
                }
                VStack(alignment: .leading, spacing: 2) {
                    label
                    updated
                }
            }
            Text(text)
                .font(BGFont.sans(14))
                .foregroundStyle(BGColor.ink)
        }
        .padding(BGSpace.control)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BGColor.sunken, in: shape)
        .overlay { shape.strokeBorder(BGColor.hairline, lineWidth: 1) }
        .accessibilityElement(children: .combine)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous)
    }

    private var label: some View {
        Text(summary.label)
            .font(BGFont.sans(12, weight: .semibold))
            .foregroundStyle(BGColor.ink2)
    }

    @ViewBuilder
    private var updated: some View {
        if let updatedLabel = summary.updatedLabel {
            Text(updatedLabel)
                .font(BGFont.sans(12))
                .monospacedDigit()
                .foregroundStyle(BGColor.ink3)
        }
    }
}

struct DenyReasonField: View {
    let guest: String
    @Binding var reason: String

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Why are you denying \(guest)?")
                .font(BGFont.sans(15, weight: .medium))
            TextEditor(text: $reason)
                .focused($isFocused)
                .font(BGFont.sans(16))
                .scrollContentBackground(.hidden)
                .frame(height: 110)
                .padding(10)
                .background(BGColor.sunken, in: RoundedRectangle(cornerRadius: BGRadius.input, style: .continuous))
                .accessibilityLabel(Text("Why are you denying \(guest)?"))
                .onChange(of: reason) {
                    if reason.count > RequestAnswer.maximumReason {
                        reason = String(reason.prefix(RequestAnswer.maximumReason))
                    }
                }
            Text("\(guest) will see this. Their card hold is released.")
                .font(BGFont.sans(14))
                .foregroundStyle(BGColor.ink2)
        }
        .foregroundStyle(BGColor.ink)
        .onAppear { isFocused = true }
    }
}

struct IDLapsedNotice: View {
    @Environment(SessionStore.self) private var session
    @State private var verifies = false

    private static let message = "Verify your ID again to approve bookings."

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(Self.message)
                .font(BGFont.sans(14))
                .foregroundStyle(BGColor.error)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onAppear { AccessibilityNotification.Announcement(Self.message).post() }
            BGButton("Verify my ID", size: .md, fullWidth: true) { verifies = true }
        }
        .fullScreenCover(isPresented: $verifies) {
            IDVerificationView(api: MemberAPI(client: .configured, session: session.provider))
        }
    }
}
