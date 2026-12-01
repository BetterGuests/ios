import Foundation

struct BookingReviews: Decodable, Equatable, Sendable {
    struct Review: Decodable, Equatable, Sendable {
        let id: String
        var authorName: String? = nil
        let rating: Int
        var comment: String? = nil
        var createdAt: String? = nil
    }

    var listingTitle: String
    let role: String
    let subjectName: String
    var canReview: Bool
    var windowClosesAt: String? = nil
    var mine: Review? = nil
    var theirs: Review? = nil

    enum State: Equatable {
        case open, written, closed, notYet
    }

    var state: State {
        if canReview { return .open }
        if mine != nil { return .written }
        return windowClosesAt == nil ? .notYet : .closed
    }

    var closesOn: String {
        windowClosesAt.map(Dates.longDay) ?? ""
    }

    func waitingForOther(now: Date = .now) -> String? {
        guard let windowClosesAt else { return nil }
        if let closes = Dates.instant(windowClosesAt), closes <= now {
            return "Reviews are closed. \(subjectName) did not write one."
        }
        return "Yours shows to others when \(subjectName) reviews, or on \(closesOn)."
    }
}

struct PendingReview: Decodable, Equatable, Identifiable, Sendable {
    let bookingId: String
    let listingTitle: String
    let role: String
    let subjectName: String

    var id: String { bookingId }
    var title: String { "Review \(role == "host" ? subjectName : listingTitle)" }
    var detail: String? { role == "host" ? listingTitle : nil }
}

struct ReviewDraft: Equatable {
    enum Step: Equatable {
        case stars, details, words
    }

    static let maximumComment = 4000
    static let ratingWords = ["Not good", "Could be better", "Okay", "Good", "Loved it"]
    static let categories: [(key: String, label: String)] = [
        ("value", "Value"), ("cleanliness", "Cleanliness"), ("accuracy", "As listed"),
        ("check_in", "Check-in"), ("communication", "Communication"), ("location", "Location"),
    ]

    let isGuest: Bool
    var step = Step.stars
    var rating = 0
    var comment = ""
    var scores: [String: Int] = [:]

    var steps: [Step] { isGuest ? [.stars, .details, .words] : [.stars, .words] }
    var position: Int { steps.firstIndex(of: step) ?? 0 }
    var written: String { comment.trimmingCharacters(in: .whitespacesAndNewlines) }
    var canSend: Bool { rating > 0 && !written.isEmpty }

    var prompts: [String] {
        let isGood = rating >= 4
        if isGuest {
            return isGood
                ? ["Spotless and comfy.", "Just like the photos.", "Easy check-in.", "The host replied fast.", "Great spot."]
                : ["It needed a better clean.", "Not quite like the photos.", "Check-in was hard.", "The host was hard to reach."]
        }
        return isGood
            ? ["Left the place spotless.", "Easy to talk to.", "Followed the house rules.", "Welcome back any time."]
            : ["Left a mess behind.", "Broke the house rules.", "Hard to reach.", "Left late."]
    }

    mutating func next() {
        step = steps[min(position + 1, steps.count - 1)]
    }

    mutating func back() {
        step = steps[max(position - 1, 0)]
    }

    mutating func add(_ prompt: String) {
        let joined = written.isEmpty ? prompt : "\(written) \(prompt)"
        comment = String(joined.prefix(Self.maximumComment))
    }

    func submission(bookingID: String) -> ReviewSubmission {
        let chosen = scores.filter { $0.value > 0 }
        return ReviewSubmission(
            bookingID: bookingID,
            rating: rating,
            comment: written,
            categories: isGuest && !chosen.isEmpty ? chosen : nil
        )
    }
}

struct ReviewSubmission: Equatable, Sendable {
    let bookingID: String
    let rating: Int
    let comment: String
    let categories: [String: Int]?

    func body() throws -> JSONBody {
        var object: [String: Any] = ["booking_id": bookingID, "rating": rating, "comment": comment]
        if let categories { object["categories"] = categories }
        return JSONBody(data: try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]))
    }
}
