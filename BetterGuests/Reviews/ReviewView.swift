import BetterGuestsUI
import SwiftUI

struct ReviewView: View {
    let bookingID: String
    let api: MemberAPI

    @State private var reviews = Loadable<BookingReviews>.loading
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BGSpace.control) {
                BGTopBar(heading, isHeading: true, onBack: { dismiss() })
                content
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .solidStatusBar()
        .background(BGColor.ground)
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
    }

    private var heading: String {
        if case .ready(let found) = reviews, found.canReview { return "Your review" }
        return "Reviews for this stay"
    }

    @ViewBuilder
    private var content: some View {
        switch reviews {
        case .loading:
            BGSkeleton(height: 180, radius: BGRadius.card)
        case .failed:
            EmptyPanel(image: "camp-lantern.webp", title: "Reviews didn’t load", message: "Check your connection.", actionLabel: "Try again") {
                reviews = .loading
                Task { await load() }
            }
        case .ready(let found):
            ready(found)
        }
    }

    @ViewBuilder
    private func ready(_ found: BookingReviews) -> some View {
        note(found.canReview ? "\(found.listingTitle) · open until \(found.closesOn)" : found.listingTitle)
        if found.canReview {
            ReviewStepsView(
                bookingID: bookingID,
                isGuest: found.role != "host",
                subjectName: found.subjectName,
                placeName: found.listingTitle,
                send: send
            )
        } else if let mine = found.mine {
            card("You wrote", mine)
            if let theirs = found.theirs {
                card("\(found.subjectName) wrote", theirs)
            } else if let waiting = found.waitingForOther() {
                note(waiting)
            }
        } else if let theirs = found.theirs {
            card("\(found.subjectName) wrote", theirs)
        } else {
            note(found.windowClosesAt == nil
                ? "Reviews open after checkout."
                : "Reviews are closed.")
        }
        BGButton("Back to the stay", variant: .ghost, size: .md) { dismiss() }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(BGFont.sans(15)).foregroundStyle(BGColor.ink2)
    }

    private func card(_ title: String, _ review: BookingReviews.Review) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(BGFont.sans(17, weight: .semibold)).accessibilityAddTraits(.isHeader)
            HStack(spacing: 12) {
                BGAvatar(name: review.authorName ?? "Guest", size: .sm)
                VStack(alignment: .leading, spacing: 2) {
                    Text(review.authorName ?? "Guest").font(BGFont.sans(15, weight: .semibold))
                    if let created = review.createdAt {
                        Text(Dates.monthYear(created)).font(BGFont.sans(13)).foregroundStyle(BGColor.ink3)
                    }
                }
            }
            HStack(spacing: 2) {
                ForEach(1...5, id: \.self) { position in
                    Image(systemName: position <= review.rating ? "star.fill" : "star")
                        .font(.system(size: 13))
                        .foregroundStyle(position <= review.rating ? BGColor.ink : BGColor.ink3)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Rated \(review.rating) out of 5"))
            if let comment = review.comment, !comment.isEmpty {
                Text(comment).font(BGFont.sans(16))
            }
        }
        .foregroundStyle(BGColor.ink)
        .padding(BGSpace.control)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liftedCard(radius: BGRadius.card)
    }

    private func send(_ review: ReviewSubmission) async -> Bool {
        do {
            try await api.createReview(review)
        } catch {
            BGErrorToast.show(APIError.reason(for: error))
            return false
        }
        if api.isSample, case .ready(var found) = reviews {
            found.canReview = false
            found.mine = .init(
                id: "mine", authorName: "You", rating: review.rating, comment: review.comment,
                createdAt: Date.now.formatted(.iso8601)
            )
            reviews = .ready(found)
        } else {
            await load()
        }
        return true
    }

    private func load() async {
        do {
            guard let found = try await api.bookingReviews(bookingID: bookingID) else {
                reviews = .failed
                return
            }
            reviews = .ready(found)
        } catch is CancellationError {
        } catch {
            if case .ready = reviews { return }
            reviews = .failed
        }
    }
}
