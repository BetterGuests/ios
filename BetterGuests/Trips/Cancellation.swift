import Foundation

struct CancellationOptions: Decodable, Equatable, Sendable {
    struct Cancelled: Decodable, Equatable, Sendable {
        let cancelledBy: String
    }

    struct Report: Decodable, Equatable, Sendable {
        let details: String
        let status: String
        let note: String?

        var isResolved: Bool { status == "resolved" }
    }

    let role: String
    var canCancel: Bool
    var canReport: Bool
    var reportClosesAt: String? = nil
    var cancellation: Cancelled? = nil
    var report: Report? = nil

    var isGuest: Bool { role != "host" }

    var warning: String {
        isGuest
            ? "The host is told. Talk to them about anything you already paid."
            : "Your guest is told. These dates stay blocked.\nThree cancellations in 12 months pause the listing."
    }

    var cancelledNotice: String { "Booking cancelled." }

    static let paidWarning = "The host is told right away."

    static let policy = "Cancelling a confirmed booking is between you and the host. Any refund of money you paid the host is theirs to give."

    var cancelledHeadline: String? {
        guard let cancellation else { return nil }
        switch cancellation.cancelledBy {
        case "expired": return "The request ran out of time"
        case "payment_failed": return "The payment did not go through"
        case "team": return "Better Guests cancelled this stay"
        case "host": return "The host cancelled"
        default: return "The guest cancelled"
        }
    }

    var reportSummary: String? {
        guard let report else { return nil }
        if report.isResolved { return (report.note ?? "Reviewed.").trimmingCharacters(in: .whitespaces) }
        return "In review."
    }
}

enum TripNotice {
    static let requestCancelled = "Request cancelled"
    static let reportSent = "Report sent"
    static let checkedIn = "You are checked in."
    static let checkedOut = "You are checked out."
    static let maximumReport = 4000
}
