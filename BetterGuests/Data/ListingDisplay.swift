import Foundation

extension Listing {
    static let sampleNights = 3
    private static let newListingWindow: TimeInterval = 2 * 24 * 60 * 60
    private static let favoriteMinimumRating = 4.9
    private static let favoriteMinimumReviews = 5
    private static let cashBackCapPercent = 25

    var place: String {
        [location.city, location.region ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    var host: String {
        guard let hostName, !hostName.isEmpty else { return "Host" }
        return hostName
    }

    var allowsPets: Bool {
        (rules ?? []).contains { $0.title.localizedCaseInsensitiveContains("pets allowed") }
    }

    var bedsLabel: String {
        let count = beds ?? 0
        return "\(count) \(count == 1 ? "bed" : "beds")"
    }

    var typeLabel: String {
        let labels = [
            "house": "house", "cabin": "cabin", "villa": "villa", "apartment": "apartment",
            "condo": "condo", "townhouse": "townhouse", "cottage": "cottage", "unique": "unique stay",
        ]
        return "Entire \(labels[propertyType ?? ""] ?? "house")"
    }

    var factsLine: String {
        let baths = (bathrooms ?? 0).formatted()
        return "\(maxGuests ?? 0) guests · \(bedrooms ?? 0) bedrooms · \(baths) baths"
    }

    var amenityLabels: [String] {
        (amenities ?? []).map { key in
            let words = key.replacingOccurrences(of: "_", with: " ")
            return words.prefix(1).uppercased() + words.dropFirst()
        }
    }

    var paragraphs: [String] {
        (description ?? "")
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    var badge: String? {
        guard let rating, rating.average >= Self.favoriteMinimumRating,
              rating.count >= Self.favoriteMinimumReviews else { return nil }
        return "Guest favorite"
    }

    var isNew: Bool {
        guard (rating?.count ?? 0) == 0, let publishedAt,
              let date = ISO8601DateFormatter.flexible(publishedAt) else { return false }
        return Date.now.timeIntervalSince(date) <= Self.newListingWindow
    }

    var hostingSince: String? {
        guard let createdAt, createdAt.count >= 4 else { return nil }
        return String(createdAt.prefix(4))
    }

    var cleaningFeeCents: Int { price?.cleaningFeeCents ?? 0 }

    var tilePrice: String? {
        guard let price else { return nil }
        let total = price.nightlyCents * Self.sampleNights + cleaningFeeCents
        let fee = cleaningFeeCents > 0 ? " with cleaning fee" : ""
        return "\(Money.format(cents: total)) for \(Self.sampleNights) nights\(fee)"
    }

    var earnsMoneyBack: Bool {
        guard let cashBack else { return true }
        return !cashBack.isEmpty
    }

    var offeredBackCents: Int {
        (cashBack ?? []).reduce(0) { $0 + $1.amountCents }
    }

    func moneyBackLimitCents(stayTotalCents: Int?) -> Int {
        if cleaningFeeCents > 0 { return cleaningFeeCents }
        guard let stayTotalCents, stayTotalCents > 0 else { return offeredBackCents }
        return min(offeredBackCents, stayTotalCents * Self.cashBackCapPercent / 100)
    }

    func moneyBackCapNote(stayTotalCents: Int?) -> String? {
        guard cleaningFeeCents == 0 else { return nil }
        let limit = moneyBackLimitCents(stayTotalCents: stayTotalCents)
        guard limit < offeredBackCents else { return nil }
        let offered = Money.format(cents: offeredBackCents)
        return "Bundles add up to \(offered). For this stay you can get \(Money.format(cents: limit)) back, \(Self.cashBackCapPercent)% of what you pay."
    }

    var photoURLs: [URL] { orderedPhotos.compactMap { PhotoLink.url($0.url) } }

    var cardPhotoURLs: [URL] { orderedPhotos.compactMap { PhotoLink.url($0.cardUrl ?? $0.url) } }

    var orderedPhotos: [Photo] {
        (photos ?? []).sorted { ($0.position ?? 0) < ($1.position ?? 0) }
    }

    static func clock(_ time: String) -> String {
        let parts = time.split(separator: ":").compactMap { Int($0) }
        guard let hour = parts.first, (0..<24).contains(hour) else { return time }
        let minute = parts.count > 1 ? parts[1] : 0
        let twelve = hour % 12 == 0 ? 12 : hour % 12
        return String(format: "%d:%02d %@", twelve, minute, hour < 12 ? "AM" : "PM")
    }
}

enum PhotoLink {
    static func url(_ value: String?) -> URL? {
        guard let value, !value.isEmpty else { return nil }
        #if DEBUG
        if value.hasPrefix("bundle://") {
            return Bundle.main.url(forResource: String(value.dropFirst("bundle://".count)), withExtension: nil)
        }
        #endif
        return URL(string: value)
    }
}

extension ISO8601DateFormatter {
    static func flexible(_ value: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: value) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: value)
    }
}
