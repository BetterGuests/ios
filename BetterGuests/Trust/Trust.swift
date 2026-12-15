import Foundation

struct TrustStatus: Decodable, Equatable, Sendable {
    let phoneVerified: Bool
    let agreementAccepted: Bool
    let currentAgreementVersion: String
    let idVerified: Bool
    let completedStays: Int

    var isComplete: Bool { phoneVerified && agreementAccepted }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        phoneVerified = (try? values.decode(Bool.self, forKey: .phoneVerified)) ?? false
        agreementAccepted = (try? values.decode(Bool.self, forKey: .agreementAccepted)) ?? false
        currentAgreementVersion = (try? values.decode(String.self, forKey: .currentAgreementVersion)) ?? ""
        idVerified = (try? values.decode(Bool.self, forKey: .idVerified)) ?? false
        completedStays = (try? values.decode(Int.self, forKey: .completedStays)) ?? 0
    }

    private enum CodingKeys: String, CodingKey {
        case phoneVerified, agreementAccepted, currentAgreementVersion, idVerified, completedStays
    }
}

struct AgreementSection: Identifiable, Sendable {
    let heading: String
    let body: String

    var id: String { heading }
}

enum BookingBlock: Hashable, Sendable {
    case basics, idCheck
}

enum Trust {
    static let stepsRequiredCode = "steps_required"
    static let phoneNotVerifiedCode = "phone_not_verified"
    static let agreementVersion = "guest-agreement-2026-11-30"
    static let agreementTitle = "BetterGuests guest agreement"

    static let agreementSections: [AgreementSection] = [
        AgreementSection(
            heading: "You book for yourself",
            body: "You are booking for yourself and will be staying. You are responsible for everyone you bring, and the number of guests will not go over what the listing allows."
        ),
        AgreementSection(
            heading: "House rules",
            body: "You will follow the listing’s house rules and the law, including rules on noise, parties, smoking and pets."
        ),
        AgreementSection(
            heading: "Damage and extra cleaning",
            body: "If you, or anyone you bring, damages the home or leaves it needing more than normal cleaning, you are responsible for the reasonable cost of repair or cleaning. If a host reports damage, we send you an itemized notice with photos or estimates, and you can respond or get your own repair estimate before anything is decided."
        ),
        AgreementSection(
            heading: "Paying for damage",
            body: "We never charge your card for damage without asking you first. Paying by card is optional: you can choose another way to pay. If you choose your card, you approve the exact amount, and we email you a receipt. This doesn’t limit your rights with your card’s issuer."
        ),
        AgreementSection(
            heading: "Your account",
            body: "Your account is for you alone. We check a verified mobile number for every guest, and sometimes an ID. If you break this agreement seriously, we may close your account and refuse new accounts linked to the same phone or card."
        )
    ]

    static func missingSteps(in error: any Error) -> [String]? {
        guard let error = error as? APIError, error.status == 403, error.code == stepsRequiredCode else { return nil }
        return error.failure?.details(as: StepsRequired.self)?.missing ?? []
    }

    static func bookingBlock(in error: any Error) -> BookingBlock? {
        if let error = error as? APIError, error.status == 403, error.code == APIError.verificationRequiredCode {
            return .idCheck
        }
        guard let missing = missingSteps(in: error) else { return nil }
        return missing == ["id_check"] ? .idCheck : .basics
    }

    static func e164(_ typed: String) -> String? {
        let trimmed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = trimmed.filter(\.isASCII).filter(\.isNumber)
        if trimmed.hasPrefix("+") { return (8...15).contains(digits.count) ? "+\(digits)" : nil }
        if digits.count == 10 { return "+1\(digits)" }
        if digits.count == 11, digits.hasPrefix("1") { return "+\(digits)" }
        return nil
    }

    private struct StepsRequired: Decodable {
        let missing: [String]
    }
}

private struct AgreementBody: Encodable { let version: String }

extension MemberAPI {
    func trustStatus() async throws -> TrustStatus {
        try await get("api/v1/trust/status", fixture: "", as: TrustStatus.self)
    }

    func syncVerifiedPhone() async throws -> TrustStatus {
        try requireSignIn()
        return try await client.send(.post, "api/v1/trust/phone", token: await session.token(), as: TrustStatus.self)
    }

    func acceptAgreement(version: String = Trust.agreementVersion) async throws -> TrustStatus {
        try requireSignIn()
        return try await client.send(
            .post, "api/v1/trust/agreement",
            body: AgreementBody(version: version),
            token: await session.token(),
            as: TrustStatus.self
        )
    }
}
