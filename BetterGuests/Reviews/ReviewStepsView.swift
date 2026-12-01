import BetterGuestsUI
import SwiftUI

struct StarInput: View {
    let label: String
    @Binding var rating: Int
    var size: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            ForEach(1...5, id: \.self) { position in
                Button { rating = position } label: {
                    Image(systemName: position <= rating ? "star.fill" : "star")
                        .font(.system(size: size * 0.8, weight: .light))
                        .foregroundStyle(position <= rating ? BGColor.ink : BGColor.ink3)
                        .frame(width: max(size, 34), height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(BGPressStyle())
                .accessibilityLabel(Text("\(position) out of 5"))
                .accessibilityAddTraits(position == rating ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(label))
    }
}

struct ReviewStepsView: View {
    let bookingID: String
    let subjectName: String
    let placeName: String
    var showsProgress = true
    let send: (ReviewSubmission) async -> Bool

    @State private var draft: ReviewDraft
    @State private var isSending = false

    init(
        bookingID: String,
        isGuest: Bool,
        subjectName: String,
        placeName: String,
        showsProgress: Bool = true,
        send: @escaping (ReviewSubmission) async -> Bool
    ) {
        self.bookingID = bookingID
        self.subjectName = subjectName
        self.placeName = placeName
        self.showsProgress = showsProgress
        self.send = send
        var draft = ReviewDraft(isGuest: isGuest)
        if let step = LaunchOptions.string("reviewstep") {
            draft.rating = 5
            draft.step = step == "words" ? .words : .details
        }
        _draft = State(initialValue: draft)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            if showsProgress { progress }
            switch draft.step {
            case .stars: stars
            case .details: details
            case .words: words
            }
        }
        .foregroundStyle(BGColor.ink)
    }

    private var progress: some View {
        HStack(spacing: 6) {
            ForEach(Array(draft.steps.enumerated()), id: \.offset) { index, _ in
                Capsule()
                    .fill(index <= draft.position ? BGColor.ink : BGColor.sunken)
                    .frame(height: 4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Question \(draft.position + 1) of \(draft.steps.count)"))
    }

    private func ask(_ text: String) -> some View {
        Text(text)
            .font(BGFont.sans(28, weight: .medium, relativeTo: .title))
            .tracking(-1.1)
            .accessibilityAddTraits(.isHeader)
    }

    private func sub(_ text: String) -> some View {
        Text(text).font(BGFont.sans(15)).foregroundStyle(BGColor.ink2)
    }

    @ViewBuilder
    private var stars: some View {
        ask(draft.isGuest ? "How was \(placeName)?" : "How was \(subjectName) as a guest?")
        VStack(spacing: 8) {
            StarInput(label: "Overall rating", rating: $draft.rating, size: 52)
            Text(draft.rating > 0 ? ReviewDraft.ratingWords[draft.rating - 1] : "Tap a star")
                .font(BGFont.sans(15))
                .foregroundStyle(BGColor.ink2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        BGButton("Next", fullWidth: true) { draft.next() }
            .disabled(draft.rating == 0)
    }

    @ViewBuilder
    private var details: some View {
        ask("Rate a few details")
        sub("Optional")
        ForEach(ReviewDraft.categories, id: \.key) { category in
            HStack {
                Text(category.label).font(BGFont.sans(15))
                Spacer()
                StarInput(
                    label: category.label,
                    rating: Binding(
                        get: { draft.scores[category.key] ?? 0 },
                        set: { draft.scores[category.key] = $0 }
                    ),
                    size: 24
                )
            }
        }
        BGButton("Next", fullWidth: true) { draft.next() }
        back
    }

    @ViewBuilder
    private var words: some View {
        ask(draft.isGuest ? "Write a review" : "Review \(subjectName)")
        VStack(alignment: .leading, spacing: 8) {
            ForEach(draft.prompts, id: \.self) { prompt in
                BGButton(LocalizedStringKey(prompt), variant: .secondary, size: .sm) { draft.add(prompt) }
            }
        }
        TextField("", text: $draft.comment, axis: .vertical)
        .lineLimit(4...8)
        .font(BGFont.sans(16))
        .padding(16)
        .background(BGColor.sunken, in: RoundedRectangle(cornerRadius: BGRadius.input, style: .continuous))
        .accessibilityLabel(Text("Your review"))
        .disabled(isSending)
        .onChange(of: draft.comment) {
            if draft.comment.count > ReviewDraft.maximumComment {
                draft.comment = String(draft.comment.prefix(ReviewDraft.maximumComment))
            }
        }
        sub("Can’t be edited. Shows once you both review, or after 14 days.")
        BGButton("Send review", isLoading: isSending, fullWidth: true) {
            Task {
                isSending = true
                _ = await send(draft.submission(bookingID: bookingID))
                isSending = false
            }
        }
        .disabled(!draft.canSend)
        back.disabled(isSending)
    }

    private var back: some View {
        BGButton("Back", variant: .ghost, size: .md, fullWidth: true) { draft.back() }
    }
}
