import Foundation

struct ListingList: Decodable {
    let listings: [Listing]
}

struct Listing: Decodable, Identifiable, Hashable {
    struct Location: Decodable, Hashable {
        let city: String
        let region: String?
        let latitude: Double?
        let longitude: Double?
    }

    struct Price: Decodable, Hashable {
        let nightlyCents: Int
        let cleaningFeeCents: Int?
    }

    struct Rating: Decodable, Hashable {
        let average: Double
        let count: Int
    }

    struct Photo: Decodable, Hashable {
        let url: String?
        let cardUrl: String?
        let position: Int?
        let altText: String?
    }

    struct Rule: Decodable, Hashable {
        let title: String
    }

    struct CashBack: Decodable, Hashable {
        let key: String
        let label: String
        let amountCents: Int
        let chores: [String]?
    }

    let id: String
    let title: String
    let summary: String?
    let description: String?
    let hostName: String?
    let hostAvatarUrl: String?
    let location: Location
    let type: String?
    let propertyType: String?
    let maxGuests: Int?
    let bedrooms: Int?
    let beds: Int?
    let bathrooms: Double?
    let minimumNights: Int?
    let checkInTime: String?
    let checkOutTime: String?
    let price: Price?
    let rating: Rating?
    let topPercent: Int?
    let amenities: [String]?
    let photos: [Photo]?
    let rules: [Rule]?
    let rulesSet: Bool?
    let cashBack: [CashBack]?
    let createdAt: String?
    let publishedAt: String?
}

struct ListingReviews: Decodable, Equatable {
    struct Review: Decodable, Identifiable, Equatable {
        let id: String
        let authorName: String?
        let rating: Double
        let comment: String?
        let createdAt: String?
    }

    struct CategoryScores: Decodable, Equatable {
        let value: Double?
        let cleanliness: Double?
        let accuracy: Double?
        let checkIn: Double?
        let communication: Double?
        let location: Double?
    }

    let count: Int
    let average: Double?
    let reviews: [Review]?
    var categories: CategoryScores?

    static let empty = ListingReviews(count: 0, average: 0, reviews: [])
}
