import Foundation

enum RequestAnswer {
    static let maximumReason = 500
    static let messagesDidNotOpen = "We could not open your messages. Try again."

    enum Refusal: Equatable {
        case needsID
        case message(String)

        init(guest: String, error: any Error) {
            if (error as? APIError)?.code == APIError.verificationRequiredCode {
                self = .needsID
            } else {
                self = .message("We could not update \(guest)’s request. \(APIError.reason(for: error))")
            }
        }
    }

    static func notice(_ verdict: Verdict, guest: String) -> String {
        switch verdict {
        case .approve: "Approved. \(guest) can pay now."
        case .deny: "Denied. \(guest) was told and your dates are free again."
        }
    }

    static func written(_ reason: String) -> String {
        reason.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func lede(waiting: Int) -> String {
        if waiting == 0 { return "No requests waiting." }
        return "\(waiting) \(waiting == 1 ? "request" : "requests") waiting. Guests are not charged until you approve."
    }

    static func queue(_ requests: [Booking], skipped: [String]) -> [Booking] {
        let fresh = requests.filter { !skipped.contains($0.id) }
        let later = skipped.compactMap { id in requests.first { $0.id == id } }
        return fresh + later
    }
}

enum Swipe {
    static let slop: CGFloat = 8
    static let tiltPerPoint = 0.04
    private static let commitShare: CGFloat = 0.35
    private static let maximumCommit: CGFloat = 140

    static func verdict(offset: CGFloat, width: CGFloat) -> Verdict? {
        guard width > 0, abs(offset) >= min(maximumCommit, width * commitShare) else { return nil }
        return offset > 0 ? .approve : .deny
    }
}

enum PhotoReview {
    static let maximumNote = 500
    static let noteRequired = "Tell your guest why."

    static func result(_ decision: PhotoDecision, chargesCleaningFee: Bool) -> String {
        switch decision {
        case .approve: "Accepted."
        case .reject:
            chargesCleaningFee
                ? "Rejected. You keep this share of the cleaning fee."
                : "Rejected. This photo will not pay cash back."
        }
    }

    static func describe(_ error: any Error) -> String {
        let fallback = "Something went wrong. Try again."
        guard let error = error as? APIError else { return fallback }
        switch error.status {
        case 503: return "Photo upload is not ready yet. Try again later."
        case 401: return "Please sign in to see this."
        case 404: return "We could not find this booking."
        case 403: return "You do not have access to this."
        case let status? where status < 500:
            return error.serverMessage.map(APIError.sentence) ?? fallback
        default:
            return error == .offline ? "You seem to be offline. Try again." : fallback
        }
    }
}
