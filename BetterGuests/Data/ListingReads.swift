import Foundation

struct ReviewSummaryReply: Decodable, Equatable {
    let summary: String?
    let reviewCount: Int
    let updatedAt: String?
}

struct NearbyPlace: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let detail: String?
    let lat: Double
    let lon: Double
    let distanceKm: Double
}

private struct NearbyReply: Decodable {
    let places: [NearbyPlace]
}

extension APIClient {
    func reviewSummary(listingID: String) async throws -> ReviewSummaryReply {
        try await get(
            "api/v1/listings/\(listingID)/reviews/summary",
            fixture: "fixture-review-summary",
            as: ReviewSummaryReply.self
        )
    }

    func nearby(listingID: String, category: String) async throws -> [NearbyPlace] {
        try await get(
            "api/v1/listings/\(listingID)/nearby",
            query: [URLQueryItem(name: "category", value: category)],
            fixture: "fixture-nearby",
            as: NearbyReply.self
        ).places
    }
}
