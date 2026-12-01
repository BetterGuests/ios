import Foundation

struct APIFailure: Equatable, Sendable {
    let status: Int
    let message: String?
    let code: String?
    let body: Data

    init(status: Int, body: Data = Data()) {
        let payload = try? JSONDecoder().decode(Payload.self, from: body)
        self.status = status
        self.message = payload?.error.flatMap { $0.isEmpty ? nil : $0 }
        self.code = payload?.code.flatMap { $0.isEmpty ? nil : $0 }
        self.body = body
    }

    func details<Details: Decodable>(as type: Details.Type) -> Details? {
        try? JSONDecoder.betterGuests.decode(Details.self, from: body)
    }

    private struct Payload: Decodable {
        let error: String?
        let code: String?
    }
}

enum APIError: Error, Equatable {
    case notConfigured
    case offline
    case unreadableResponse
    case signedOut
    case notFound
    case conflict(APIFailure)
    case failed(APIFailure)

    static let verificationRequiredCode = "verification_required"

    init(_ failure: APIFailure) {
        switch failure.status {
        case 401: self = .signedOut
        case 404: self = .notFound
        case 409: self = .conflict(failure)
        default: self = .failed(failure)
        }
    }

    var failure: APIFailure? {
        switch self {
        case .conflict(let failure), .failed(let failure): failure
        case .notConfigured, .offline, .unreadableResponse, .signedOut, .notFound: nil
        }
    }

    var status: Int? {
        switch self {
        case .signedOut: 401
        case .notFound: 404
        default: failure?.status
        }
    }

    var code: String? { failure?.code }

    var serverMessage: String? { failure?.message }

    static func reason(for error: any Error) -> String {
        guard let error = error as? APIError else { return fallbackReason }
        if error == .offline { return "You seem to be offline. Try again." }
        if error == .signedOut { return "Sign in again, then try once more." }
        if let status = error.status, status >= 500 { return "Something broke on our side. Try again." }
        guard let message = error.serverMessage else { return fallbackReason }
        return sentence(message)
    }

    static func sentence(_ message: String) -> String {
        let capitalized = message.prefix(1).uppercased() + message.dropFirst()
        guard let last = capitalized.last, !".!?".contains(last) else { return capitalized }
        return capitalized + "."
    }

    private static let fallbackReason = "That did not go through. Try again."
}
