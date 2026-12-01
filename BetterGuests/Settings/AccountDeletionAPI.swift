import Foundation

struct DeletionBlocker: Decodable, Equatable, Sendable, Identifiable {
    let reason: String
    let bookingId: String
    let listingTitle: String

    var id: String { "\(reason)-\(bookingId)" }

    var explanation: String {
        switch reason {
        case "payment_open": "A payment for \(listingTitle) is still open."
        case "refund_failed": "A refund for \(listingTitle) did not go through."
        case "payout_owed": "You are owed a payout for \(listingTitle)."
        default: "\(listingTitle) needs your attention."
        }
    }
}

struct DeletionPreview: Decodable, Equatable, Sendable {
    let allowed: Bool
    let blockers: [DeletionBlocker]
    let hostedStaysToCancel: Int
    let tripsAhead: Int
}

struct EmailPreferences: Codable, Equatable, Sendable {
    var picks: Bool
}

extension MemberAPI {
    func deletionPreview() async throws -> DeletionPreview {
        if isSample { return DeletionPreview(allowed: true, blockers: [], hostedStaysToCancel: 0, tripsAhead: 0) }
        return try await get("api/v1/account/deletion", fixture: "", as: DeletionPreview.self)
    }

    /// Permanent. Throws `APIError.conflict` (code `account_deletion_blocked`) when blockers exist.
    func deleteAccount() async throws {
        try requireSignIn()
        if isSample { return }
        try await client.send(.delete, "api/v1/account", token: await session.token())
    }

    func emailPreferences() async throws -> EmailPreferences {
        if isSample { return EmailPreferences(picks: true) }
        return try await get("api/v1/email/preferences", fixture: "", as: EmailPreferences.self)
    }

    func saveEmailPreferences(_ preferences: EmailPreferences) async throws {
        try requireSignIn()
        if isSample { return }
        try await client.send(.put, "api/v1/email/preferences", body: preferences, token: await session.token())
    }
}
