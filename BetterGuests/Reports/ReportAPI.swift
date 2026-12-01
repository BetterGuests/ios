import Foundation

enum ReportTarget: String, Sendable {
    case listing, host, guest

    var title: String {
        switch self {
        case .listing: "Report this listing"
        case .host: "Report this host"
        case .guest: "Report this guest"
        }
    }

    /// Same reasons the server accepts for each target (internal/reports/service.go).
    var reasons: [ReportReason] {
        switch self {
        case .listing: [.inaccurate, .notReal, .scam, .other]
        case .host: [.scam, .offPlatformPayment, .harassment, .discrimination, .unsafe, .other]
        case .guest: [.propertyDamage, .scam, .offPlatformPayment, .harassment, .discrimination, .unsafe, .other]
        }
    }
}

enum ReportReason: String, Sendable, CaseIterable, Identifiable {
    case inaccurate
    case notReal = "not_real"
    case scam
    case unsafe
    case offPlatformPayment = "off_platform_payment"
    case harassment
    case discrimination
    case propertyDamage = "property_damage"
    case other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .inaccurate: "The listing is not accurate"
        case .notReal: "This place is not real"
        case .scam: "It looks like a scam"
        case .unsafe: "It feels unsafe"
        case .offPlatformPayment: "Asked to pay outside Better Guests"
        case .harassment: "Harassment or abuse"
        case .discrimination: "Discrimination"
        case .propertyDamage: "Damage to the property"
        case .other: "Something else"
        }
    }
}

/// What is being reported. The server wants exactly one anchor id for the subject.
enum ReportSubject: Equatable, Sendable {
    case listing(id: String)
    case conversation(id: String, target: ReportTarget)
    case booking(id: String, target: ReportTarget)

    var target: ReportTarget {
        switch self {
        case .listing: .listing
        case .conversation(_, let target), .booking(_, let target): target
        }
    }
}

struct ReportRequest: Encodable, Equatable, Sendable {
    let target: String
    let reason: String
    let details: String
    var listingId: String?
    var bookingId: String?
    var conversationId: String?

    init(subject: ReportSubject, reason: ReportReason, details: String) {
        target = subject.target.rawValue
        self.reason = reason.rawValue
        self.details = details.trimmingCharacters(in: .whitespacesAndNewlines)
        switch subject {
        case .listing(let id): listingId = id
        case .conversation(let id, _): conversationId = id
        case .booking(let id, _): bookingId = id
        }
    }
}

enum ReportLimits {
    static let maximumDetails = 4000
}

extension MemberAPI {
    func fileReport(_ request: ReportRequest) async throws {
        try requireSignIn()
        if isSample { return }
        try await client.send(.post, "api/v1/reports", body: request, token: await session.token())
    }
}
