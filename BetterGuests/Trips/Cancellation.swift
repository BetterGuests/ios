import Foundation

struct CancellationOptions: Decodable, Equatable, Sendable {
    struct Cancelled: Decodable, Equatable, Sendable {
        let cancelledBy: String
        let refundCents: Int
        let refundStatus: String?
    }

    struct Report: Decodable, Equatable, Sendable {
        let details: String
        let status: String
        let refundCents: Int?
        let refundStatus: String?
        let note: String?

        var isResolved: Bool { status == "resolved" }
    }

    let role: String
    var canCancel: Bool
    let amountCents: Int
    var cleaningFeeCents: Int? = nil
    let refundCents: Int
    var freeUntil: String? = nil
    var canReport: Bool
    var reportClosesAt: String? = nil
    var cancellation: Cancelled? = nil
    var report: Report? = nil

    var isGuest: Bool { role != "host" }

    var warning: String {
        let refund = Money.format(cents: refundCents)
        if !isGuest {
            return "Your guest gets back all \(refund). These dates stay blocked.\nThree cancellations in 12 months pause the listing."
        }
        var lines = ["You get back \(refund) of \(Money.format(cents: amountCents))."]
        if let fee = cleaningFeeCents, fee > 0 {
            lines.append("That includes your whole \(Money.format(cents: fee)) cleaning fee.")
        }
        return lines.joined(separator: "\n")
    }

    func warning(timeZone: String) -> String {
        guard isGuest, let freeUntil else { return warning }
        return "\(warning)\nFull refund until \(Dates.moment(freeUntil, timeZone: timeZone))."
    }

    var cancelledNotice: String {
        let refund = cancellation?.refundCents ?? 0
        guard refund > 0 else { return "Booking cancelled." }
        return isGuest
            ? "Booking cancelled. \(Money.format(cents: refund)) is on its way back to your card."
            : "Booking cancelled. Your guest gets \(Money.format(cents: refund)) back."
    }

    var cancelledHeadline: String? {
        guard let cancellation else { return nil }
        switch cancellation.cancelledBy {
        case "expired": return "The request ran out of time"
        case "team": return "Better Guests cancelled this stay"
        case "host": return "The host cancelled"
        default: return "The guest cancelled"
        }
    }

    var cancelledSummary: String? {
        guard let cancellation else { return nil }
        let refund = Money.format(cents: cancellation.refundCents)
        let recipient = isGuest ? "your card" : "the guest"
        switch cancellation.refundStatus {
        case "failed":
            return "The \(refund) refund to \(recipient) failed. Our team will send it another way."
        case "returned":
            return "\(refund) was returned to \(isGuest ? "you" : "the guest") another way."
        default:
            if cancellation.refundCents > 0 {
                let verb = cancellation.refundStatus == "succeeded" ? "was refunded to" : "is on its way back to"
                return "\(refund) \(verb) \(recipient)."
            }
            return ["expired", "team"].contains(cancellation.cancelledBy) ? "No charge was made." : "No refund was due."
        }
    }

    var reportSummary: String? {
        guard let report else { return nil }
        var summary = report.isResolved
            ? "Refund: \(Money.format(cents: report.refundCents ?? 0)). \(report.note ?? "")"
                .trimmingCharacters(in: .whitespaces)
            : "In review. The host payout is on hold."
        if report.refundStatus == "failed" {
            summary += " The refund did not go through. Our team has to send it another way."
        }
        return summary
    }
}

enum TripNotice {
    static let requestCancelled = "Request cancelled"
    static let reportSent = "Report sent"
    static let checkedIn = "You are checked in."
    static let checkedOut = "You are checked out."
    static let maximumReport = 4000
}
