import Foundation

private struct StartIDRequest: Encodable {
    let consent: Bool
    let policyVersion: String
}

private struct ClaimIDRequest: Encodable {
    let token: String
}

/// Our own server's ID check routes (`/api/v1/identity/*`, `/api/v1/verification/*`).
extension MemberAPI {
    private static let identity = "api/v1/identity"

    func verificationStanding() async throws -> VerificationStanding {
        try await get("api/v1/verification/status", fixture: "", as: VerificationStanding.self)
    }

    func idRequirements() async throws -> IDRequirements {
        do {
            return try await get("\(Self.identity)/requirements", fixture: "", as: IDRequirements.self)
        } catch let error as APIError where error.status == 404 {
            return .documentOnly
        }
    }

    func latestIDStatus() async throws -> IDSession {
        try await get("\(Self.identity)/status", fixture: "", as: IDSession.self)
    }

    func idSessionStatus(id: String) async throws -> IDSession {
        try await get("\(Self.identity)/sessions/\(id)/status", fixture: "", as: IDSession.self)
    }

    func startIDSession(policyVersion: String) async throws -> IDStarted {
        try requireSignIn()
        return try await client.send(
            .post,
            "\(Self.identity)/sessions",
            body: StartIDRequest(consent: true, policyVersion: policyVersion),
            token: await session.token()
        )
    }

    /// Joins a check that was started on another device (the token comes from a QR code fragment).
    func claimIDSession(token: String) async throws -> IDSession {
        try requireSignIn()
        return try await client.send(
            .post,
            "\(Self.identity)/sessions/claim",
            body: ClaimIDRequest(token: token),
            token: await session.token()
        )
    }

    func uploadIDPhoto(
        sessionID: String,
        kind: IDDocumentType,
        side: IDSide,
        issuer: String,
        skipBarcode: Bool,
        jpeg: Data
    ) async throws -> IDUpload {
        try requireSignIn()
        var query = [
            URLQueryItem(name: "side", value: side.rawValue),
            URLQueryItem(name: "document_type", value: kind.rawValue),
        ]
        query += IDFlow.submitQuery(issuer: issuer, skipBarcode: skipBarcode)
        return try await client.sendBytes(
            jpeg,
            contentType: TripPhoto.contentType,
            to: "\(Self.identity)/sessions/\(sessionID)/upload",
            query: query,
            token: await session.token()
        )
    }

    func submitIDSession(id: String, issuer: String, skipBarcode: Bool) async throws -> IDSession {
        try requireSignIn()
        return try await client.send(
            .post,
            "\(Self.identity)/sessions/\(id)/submit",
            query: IDFlow.submitQuery(issuer: issuer, skipBarcode: skipBarcode),
            token: await session.token()
        )
    }

    func cancelIDSession(id: String) async throws -> IDSession {
        try requireSignIn()
        return try await client.send(.post, "\(Self.identity)/sessions/\(id)/cancel", token: await session.token())
    }

    /// `DELETE /api/v1/verification/data`: erases the account's stored ID check data.
    func deleteIDData() async throws {
        try requireSignIn()
        try await client.send(.delete, "api/v1/verification/data", token: await session.token())
    }
}
