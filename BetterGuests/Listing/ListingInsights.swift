import Foundation

struct ReviewHighlight: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let score: KeyPath<ListingReviews.CategoryScores, Double?>

    private static let minimumScore = 4.9
    private static let minimumReviews = 3
    private static let maximumShown = 2

    private static let all = [
        ReviewHighlight(
            id: "communication", symbol: "bubble.left", title: "Warm, helpful hosting",
            score: \.communication
        ),
        ReviewHighlight(
            id: "cleanliness", symbol: "sun.max", title: "Sparkling clean",
            score: \.cleanliness
        ),
        ReviewHighlight(
            id: "check_in", symbol: "key", title: "Smooth check-in",
            score: \.checkIn
        ),
        ReviewHighlight(
            id: "location", symbol: "mappin", title: "Great location",
            score: \.location
        ),
    ]

    static func earned(by reviews: ListingReviews) -> [ReviewHighlight] {
        guard reviews.count >= minimumReviews, let scores = reviews.categories else { return [] }
        return Array(all.filter { (scores[keyPath: $0.score] ?? 0) >= minimumScore }.prefix(maximumShown))
    }
}

struct CategoryRating: Identifiable {
    let id: String
    let symbol: String
    let value: Double

    static func rated(_ scores: ListingReviews.CategoryScores?) -> [CategoryRating] {
        guard let scores else { return [] }
        let all: [(String, String, Double?)] = [
            ("Value", "dollarsign.circle", scores.value),
            ("Cleanliness", "sun.max", scores.cleanliness),
            ("As listed", "checkmark.circle", scores.accuracy),
            ("Check-in", "key", scores.checkIn),
            ("Communication", "bubble.left", scores.communication),
            ("Location", "mappin.and.ellipse", scores.location),
        ]
        return all.compactMap { label, symbol, value in
            value.map { CategoryRating(id: label, symbol: symbol, value: $0) }
        }
    }
}

struct RatingShare: Identifiable {
    let stars: Int
    let share: Double

    var id: Int { stars }

    static func spread(_ reviews: [ListingReviews.Review], totalCount: Int) -> [RatingShare] {
        guard !reviews.isEmpty, reviews.count >= totalCount else { return [] }
        return [5, 4, 3, 2, 1].map { stars in
            let matching = reviews.filter { Int($0.rating.rounded()) == stars }.count
            return RatingShare(stars: stars, share: Double(matching) / Double(reviews.count))
        }
    }
}

enum RareFind {
    static let windowNights = 60
    private static let minimumTakenShare = 0.6

    static func applies(to booked: [BookedRange], today: CalendarDay = .today) -> Bool {
        let taken = (0..<windowNights).filter { offset in
            booked.contains { $0.covers(night: today.adding(days: offset)) }
        }.count
        return Double(taken) >= Double(windowNights) * minimumTakenShare
    }
}

extension DateSelection {
    private static let searchDays = 730

    private func isStillOpen(_ booked: [BookedRange]) -> Bool {
        guard let start, start >= .today else { return false }
        guard let end else { return !booked.contains { $0.covers(night: start) } }
        return !booked.contains { $0.overlaps(from: start, to: end) }
    }

    func orFirstOpenStay(booked: [BookedRange], minimumNights: Int, today: CalendarDay = .today) -> DateSelection {
        if isStillOpen(booked) { return self }
        let nights = max(1, minimumNights)
        for ahead in 1...Self.searchDays {
            let start = today.adding(days: ahead)
            let end = start.adding(days: nights)
            if !booked.contains(where: { $0.overlaps(from: start, to: end) }) {
                return DateSelection(start: start, end: end)
            }
        }
        return DateSelection()
    }
}

extension ReviewSummaryReply {
    var label: String {
        "AI summary of \(reviewCount) guest \(reviewCount == 1 ? "review" : "reviews")"
    }

    var updatedLabel: String? {
        guard let updatedAt, let date = Dates.calendarDay(updatedAt) else { return nil }
        let day = date.formatted(
            Date.FormatStyle(locale: Locale(identifier: "en_US"), timeZone: .gmt).month(.abbreviated).day()
        )
        return "Updated \(day)"
    }
}

struct Bedroom: Identifiable {
    let number: Int
    let photoIndex: Int?

    var id: Int { number }
    var name: String { "Bedroom \(number)" }

    static func all(in listing: Listing) -> [Bedroom] {
        let captions = listing.orderedPhotos.filter { PhotoLink.url($0.url) != nil }.map { $0.altText ?? "" }
        return (0..<max(listing.bedrooms ?? 0, 0)).map { index in
            let number = index + 1
            return Bedroom(number: number, photoIndex: photoIndex(captions, number: number))
        }
    }

    private static func photoIndex(_ captions: [String], number: Int) -> Int? {
        func first(_ pattern: String) -> Int? {
            captions.firstIndex { $0.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }
        }
        if let exact = first("bedroom\\s*\(number)\\b") { return exact }
        return number == 1 ? first("bedroom") : nil
    }
}
