import Foundation

enum RequestAnswer {
    static let maximumReason = 500
    static let messagesDidNotOpen = "Messages did not open. Try again."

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
        case .approve: "Approved. \(guest) is booked."
        case .deny: "Request from \(guest) denied."
        }
    }

    static func written(_ reason: String) -> String {
        reason.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func lede(waiting: Int) -> String {
        if waiting == 0 { return "No requests waiting." }
        return "\(waiting) \(waiting == 1 ? "request" : "requests") waiting."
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
