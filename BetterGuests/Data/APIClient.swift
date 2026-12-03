import Foundation

enum HTTPMethod: String, Sendable {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case patch = "PATCH"
    case delete = "DELETE"
}

struct APIClient: Sendable {
    enum Source: Sendable {
        case remote(URL)
        #if DEBUG
        case fixtures
        #endif
        case unconfigured
    }

    let source: Source
    var urlSession = URLSession.shared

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
        #if DEBUG
        if case .fixtures = source { return true }
        #endif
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

    func quote(listingID: String, dates: StayDates, token: String? = nil) async throws -> Quote {
        #if DEBUG
        if usesFixtures { return try await sampleQuote(listingID: listingID, dates: dates) }
        #endif
        return try await get(
            "api/v1/listings/\(listingID)/quote",
            query: [
                URLQueryItem(name: "starts_on", value: dates.startsOn),
                URLQueryItem(name: "ends_on", value: dates.endsOn),
            ],
            token: token,
            fixture: "",
            as: Quote.self
        )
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
        #if DEBUG
        case .fixtures:
            guard let url = Bundle.main.url(forResource: fixture, withExtension: "json") else { throw APIError.notFound }
            data = try Data(contentsOf: url)
        #endif
        case .remote:
            data = try await perform(.get, path, query: query, token: token)
        }
        return try decode(data)
    }

    func send<Response: Decodable>(
        _ method: HTTPMethod,
        _ path: String,
        query: [URLQueryItem] = [],
        body: (any Encodable)? = nil,
        token: String?,
        as type: Response.Type = Response.self
    ) async throws -> Response {
        try decode(try await perform(method, path, query: query, body: body, token: token))
    }

    func send(
        _ method: HTTPMethod,
        _ path: String,
        query: [URLQueryItem] = [],
        body: (any Encodable)? = nil,
        token: String?
    ) async throws {
        _ = try await perform(method, path, query: query, body: body, token: token)
    }

    /// Sends raw bytes (a photo) as the request body and decodes the JSON reply.
    func sendBytes<Response: Decodable>(
        _ data: Data,
        contentType: String,
        to path: String,
        query: [URLQueryItem] = [],
        token: String?,
        as type: Response.Type = Response.self
    ) async throws -> Response {
        try decode(try await perform(.post, path, query: query, raw: (data, contentType), token: token))
    }

    func upload(_ data: Data, to url: URL, contentType: String) async throws {
        var request = URLRequest(url: url)
        request.httpMethod = HTTPMethod.put.rawValue
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        let response: URLResponse
        do {
            (_, response) = try await urlSession.upload(for: request, from: data)
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw APIError.offline
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw APIError(APIFailure(status: status)) }
    }

    private func perform(
        _ method: HTTPMethod,
        _ path: String,
        query: [URLQueryItem] = [],
        body: (any Encodable)? = nil,
        raw: (data: Data, contentType: String)? = nil,
        token: String?
    ) async throws -> Data {
        guard case .remote(let base) = source else { throw APIError.notConfigured }
        var url = base.appending(path: path)
        if !query.isEmpty { url.append(queryItems: query) }
        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let raw {
            request.setValue(raw.contentType, forHTTPHeaderField: "Content-Type")
            request.httpBody = raw.data
        } else if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try (body as? JSONBody)?.data ?? JSONEncoder.betterGuests.encode(body)
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw APIError.offline
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw APIError(APIFailure(status: status, body: data)) }
        return data
    }

    private func decode<Response: Decodable>(_ data: Data) throws -> Response {
        do {
            return try JSONDecoder.betterGuests.decode(Response.self, from: data)
        } catch {
            throw APIError.unreadableResponse
        }
    }
}

struct JSONBody: Encodable, Sendable {
    let data: Data

    func encode(to encoder: any Encoder) throws {
        throw EncodingError.invalidValue(
            data, .init(codingPath: encoder.codingPath, debugDescription: "send the prepared bytes")
        )
    }
}

extension JSONDecoder {
    static var betterGuests: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }
}

extension JSONEncoder {
    static var betterGuests: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        return encoder
    }
}
