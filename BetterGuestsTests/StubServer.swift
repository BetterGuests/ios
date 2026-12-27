import Foundation
@testable import BetterGuests

final class StubServer: URLProtocol, @unchecked Sendable {
    struct Reply {
        var status = 200
        var body = ""
        var failure: URLError.Code?
    }

    struct Seen {
        let method: String
        let url: URL
        let headers: [String: String]
        let body: Data

        var json: [String: String]? { try? JSONDecoder().decode([String: String].self, from: body) }
    }

    nonisolated(unsafe) static var reply = Reply()
    nonisolated(unsafe) static var seen: [Seen] = []
    nonisolated(unsafe) static var later: [Reply] = []

    static func client(_ reply: Reply, then later: [Reply] = []) -> APIClient {
        self.reply = reply
        self.later = later
        seen = []
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubServer.self]
        var client = APIClient(source: .remote(URL(string: "http://server.test")!))
        client.urlSession = URLSession(configuration: configuration)
        return client
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let url = request.url!
        Self.seen.append(Seen(
            method: request.httpMethod ?? "",
            url: url,
            headers: request.allHTTPHeaderFields ?? [:],
            body: request.httpBody ?? request.httpBodyStream.map(Self.drain) ?? Data()
        ))
        let reply = Self.reply
        if !Self.later.isEmpty { Self.reply = Self.later.removeFirst() }
        if let failure = reply.failure {
            client?.urlProtocol(self, didFailWithError: URLError(failure))
            return
        }
        let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    private static func drain(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}

struct TokenSession: SessionProvider {
    var user: SessionUser? = SessionUser(firstName: "Test", lastName: "Host", avatarURL: nil, bio: "", work: "", lives: "")
    func token() async -> String? { "test-token" }
}

enum Sample {
    static func bookingJSON(status: String) -> String {
        """
        {"id":"b1","listing_id":"l1","status":"\(status)","role":"host",
        "starts_on":"2026-12-12T00:00:00Z","ends_on":"2026-12-15T00:00:00Z","nights":3,
        "nightly_price_cents":10000,"stay_cents":30000,"total_cents":30000,
        "listing_title":"Quiet Loft","guest_name":"Jordan","guest_verified":true,"currency":"usd"}
        """
    }

    static func booking(id: String = "b1", status: String = "requested") throws -> Booking {
        let json = bookingJSON(status: status).replacingOccurrences(of: "\"b1\"", with: "\"\(id)\"")
        return try JSONDecoder.betterGuests.decode(Booking.self, from: Data(json.utf8))
    }
}
