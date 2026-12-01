import Foundation

struct GuestReviews: Decodable {
    struct Review: Decodable, Identifiable {
        let id: String
        let authorName: String
        let rating: Int
        let comment: String
        let createdAt: String
    }

    let count: Int
    let average: Double
    let reviews: [Review]?

    var label: String {
        let stars = average.formatted(.number.locale(Locale(identifier: "en_US")).precision(.fractionLength(1)))
        return "★ \(stars) · \(count) \(count == 1 ? "host review" : "host reviews")"
    }
}

struct GuestReviewSummary: Decodable {
    let summary: String?
    let reviewCount: Int
    let updatedAt: String?

    var text: String? {
        let trimmed = (summary ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    var label: String { "AI summary of \(reviewCount) host \(reviewCount == 1 ? "review" : "reviews")" }

    var updatedLabel: String? {
        guard let updatedAt, Dates.instant(updatedAt) != nil else { return nil }
        return "Updated \(Dates.monthDay(updatedAt))"
    }
}
