import Foundation

struct PublicProfile: Decodable {
    struct Reviews: Decodable {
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
    }

    let id: String
    let name: String
    let avatarUrl: String?
    let memberSince: String
    let verified: Bool
    let listingIds: [String]?
    let guestReviews: Reviews
}
