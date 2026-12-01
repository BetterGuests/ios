import Foundation

struct ComplianceStatus: Decodable, Equatable, Sendable {
    let adultConfirmed: Bool
    let biometricConsent: Bool
}

enum Compliance {
    static let minimumAge = 18
    static let biometricKind = "biometric"
    /// Must match `BiometricPolicyVersion` on the server (internal/identity/domain.go).
    static let biometricPolicyVersion = "native-id-face-2026-11-30"
    static let underageCode = "underage"
    static let ageRequiredCode = "age_confirmation_required"

    /// Server expects `YYYY-MM-DD`.
    static func dateOfBirth(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func isAdult(born date: Date, now: Date = .now, calendar: Calendar = .current) -> Bool {
        guard let cutoff = calendar.date(byAdding: .year, value: -minimumAge, to: now) else { return false }
        return date <= cutoff
    }
}

private struct AgeBody: Encodable { let dateOfBirth: String }
private struct ConsentBody: Encodable { let kind: String; let policyVersion: String }

extension MemberAPI {
    func complianceStatus() async throws -> ComplianceStatus {
        if isSample { return ComplianceStatus(adultConfirmed: true, biometricConsent: false) }
        return try await get("api/v1/compliance/status", fixture: "", as: ComplianceStatus.self)
    }

    func confirmAge(dateOfBirth: Date) async throws {
        try requireSignIn()
        if isSample { return }
        try await client.send(
            .post, "api/v1/compliance/age",
            body: AgeBody(dateOfBirth: Compliance.dateOfBirth(dateOfBirth)),
            token: await session.token()
        )
    }

    func grantBiometricConsent() async throws {
        try requireSignIn()
        if isSample { return }
        try await client.send(
            .post, "api/v1/compliance/consents",
            body: ConsentBody(kind: Compliance.biometricKind, policyVersion: Compliance.biometricPolicyVersion),
            token: await session.token()
        )
    }
}
