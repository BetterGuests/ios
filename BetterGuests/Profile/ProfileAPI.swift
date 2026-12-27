import Foundation

enum ProfileImage {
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
        if client.usesFixtures {
            return try await client.get("", fixture: "fixture-profile", as: PublicProfile.self)
        }
        return try await client.get(
            "api/v1/users/\(id)", token: await session.token(), fixture: "", as: PublicProfile.self
        )
    }
}
