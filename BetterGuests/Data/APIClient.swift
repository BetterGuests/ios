import Foundation

enum APIError: Error, Equatable {
    case notConfigured
    case notFound
    case signedOut
    case badStatus(Int)
    case conflict(String)
}

struct APIClient: Sendable {
    enum Source: Sendable {
        case remote(URL)
        case fixtures
        case unconfigured
    }

    let source: Source

    static let configured = APIClient(source: configuredSource())

    private static func configuredSource() -> Source {
        let value = Bundle.main.object(forInfoDictionaryKey: "BGAPIBaseURL") as? String ?? ""
        if let url = URL(string: value), url.scheme != nil, url.host() != nil {
            return .remote(url)
        }
        #if DEBUG
        return .fixtures
        #else
        return .unconfigured
        #endif
    }

    var usesFixtures: Bool {
        if case .fixtures = source { return true }
        return false
    }

    func listings() async throws -> [Listing] {
        try await get("api/v1/listings", fixture: "fixture-listings", as: ListingList.self).listings
    }

    func listing(id: String) async throws -> Listing {
        if usesFixtures {
            guard let match = try await listings().first(where: { $0.id == id }) else { throw APIError.notFound }
            return match
        }
        return try await get("api/v1/listings/\(id)", fixture: "", as: Listing.self)
    }

    func reviews(listingID: String) async throws -> ListingReviews {
        try await get("api/v1/listings/\(listingID)/reviews", fixture: "fixture-reviews", as: ListingReviews.self)
    }

    func bookedDates(listingID: String) async throws -> [BookedRange] {
        try await get("api/v1/listings/\(listingID)/booked-dates", fixture: "fixture-booked", as: BookedDates.self).booked
    }

    func delete(_ path: String, token: String?) async throws {
        guard case .remote(let base) = source else { throw APIError.notConfigured }
        var request = URLRequest(url: base.appending(path: path))
        request.httpMethod = "DELETE"
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (body, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 409, let reason = try? JSONDecoder().decode([String: String].self, from: body)["error"] {
            throw APIError.conflict(reason)
        }
        guard (200..<300).contains(status) else { throw APIError.badStatus(status) }
    }

    func get<Response: Decodable>(
        _ path: String,
        query: [URLQueryItem] = [],
        token: String? = nil,
        fixture: String,
        as type: Response.Type
    ) async throws -> Response {
        let data: Data
        switch source {
        case .unconfigured:
            throw APIError.notConfigured
        case .fixtures:
            guard let url = Bundle.main.url(forResource: fixture, withExtension: "json") else { throw APIError.notFound }
            data = try Data(contentsOf: url)
        case .remote(let base):
            var url = base.appending(path: path)
            if !query.isEmpty { url.append(queryItems: query) }
            var request = URLRequest(url: url)
            if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
            let (body, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 404 || status == 400 { throw APIError.notFound }
            if status == 401 || status == 403 { throw APIError.signedOut }
            guard (200..<300).contains(status) else { throw APIError.badStatus(status) }
            data = body
        }
        return try JSONDecoder.betterGuests.decode(Response.self, from: data)
    }
}

extension JSONDecoder {
    static var betterGuests: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }
}
