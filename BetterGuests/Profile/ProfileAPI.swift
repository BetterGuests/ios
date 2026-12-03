import Foundation

private struct BannerTicketRequest: Encodable {
    let contentType: String
    let sizeBytes: Int
}

private struct BannerTicket: Decodable {
    let uploadUrl: String
    let bannerKey: String
}

private struct BannerSave: Encodable {
    let bannerKey: String
}

private struct BannerReply: Decodable {
    let url: String?
}

struct ReportSubmission: Encodable, Equatable, Sendable {
    let target: String
    let reason: String
    let details: String
    let conversationId: String
}

enum ReportReason: String, CaseIterable, Identifiable, Sendable {
    case scam
    case offPlatformPayment = "off_platform_payment"
    case harassment
    case discrimination
    case unsafe
    case other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .scam: "Scam or fraud"
        case .offPlatformPayment: "Asked to pay or talk off Better Guests"
        case .harassment: "Harassment or abuse"
        case .discrimination: "Discrimination"
        case .unsafe: "Safety concern"
        case .other: "Something else"
        }
    }
}

enum ProfileImage {
    static let bannerType = "image/jpeg"
    static let maximumBytes = 5 << 20

    static func describe(_ error: any Error) -> String {
        let fallback = "Something went wrong. Try again."
        guard let error = error as? APIError else { return fallback }
        if error == .offline { return "The upload did not finish. Check your connection and try again." }
        switch error.status {
        case 503: return "Photo upload is not ready yet. Try again later."
        case 401: return "Please sign in to do this."
        case 429: return "Too many tries. Wait a moment and try again."
        case let status? where status < 500: return error.serverMessage.map(APIError.sentence) ?? fallback
        default: return fallback
        }
    }
}

extension MemberAPI {
    func publicProfile(id: String) async throws -> PublicProfile {
        // The server serves other people's profiles without a sign-in.
        if client.usesFixtures {
            return try await client.get("", fixture: "fixture-profile", as: PublicProfile.self)
        }
        return try await client.get(
            "api/v1/users/\(id)", token: await session.token(), fixture: "", as: PublicProfile.self
        )
    }

    func bannerURL() async throws -> URL? {
        if isSample { return nil }
        let reply = try await get("api/v1/profile/banner", fixture: "", as: BannerReply.self)
        return reply.url.flatMap { $0.isEmpty ? nil : URL(string: $0) }
    }

    func saveBanner(_ jpeg: Data) async throws -> URL? {
        try requireSignIn()
        if isSample { return nil }
        let ticket: BannerTicket = try await client.send(
            .post,
            "api/v1/profile/banner/upload",
            body: BannerTicketRequest(contentType: ProfileImage.bannerType, sizeBytes: jpeg.count),
            token: await session.token()
        )
        guard let url = URL(string: ticket.uploadUrl) else { throw APIError.unreadableResponse }
        try await client.upload(jpeg, to: url, contentType: ProfileImage.bannerType)
        let saved: BannerReply = try await client.send(
            .put, "api/v1/profile/banner", body: BannerSave(bannerKey: ticket.bannerKey), token: await session.token()
        )
        return saved.url.flatMap { URL(string: $0) }
    }

    func removeBanner() async throws {
        try requireSignIn()
        if isSample { return }
        try await client.send(.delete, "api/v1/profile/banner", token: await session.token())
    }

    func report(_ submission: ReportSubmission) async throws {
        try requireSignIn()
        if isSample { return }
        try await client.send(.post, "api/v1/reports", body: submission, token: await session.token())
    }
}
