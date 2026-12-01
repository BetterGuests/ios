import Foundation

enum TripAction: Equatable {
    case none, pay, checkIn, checkout, review, seeReviews, rebook
}

struct TripStep: Identifiable, Equatable {
    enum State { case done, now, todo }

    let id: String
    let label: String
    let detail: String
    let state: State
}

enum CheckoutWindow: Equatable {
    case notYet, open, done, none

    static let lead: TimeInterval = 3 * 60 * 60

    init(stay: TripStay, isGuest: Bool, now: Date = .now) {
        guard isGuest else {
            self = .none
            return
        }
        if ["checked_out", "completed"].contains(stay.phase) {
            self = .done
        } else if !["check_in_open", "checked_in"].contains(stay.phase) {
            self = .none
        } else if let opens = Self.opensAt(stay) {
            self = now < opens ? .notYet : .open
        } else {
            self = .notYet
        }
    }

    static func opensAt(_ stay: TripStay) -> Date? {
        if let opens = stay.checkOutOpensAt.flatMap(Dates.instant) { return opens }
        return Dates.instant(stay.checkOutAt).map { $0.addingTimeInterval(-lead) }
    }

    static func timeUntil(_ moment: Date, now: Date = .now) -> String {
        let left = moment.timeIntervalSince(now)
        guard left > 0 else { return "now" }
        if left >= 2 * 86_400 { return "\(Int(left / 86_400)) days" }
        let hours = Int(left / 3600)
        let minutes = Int((left.truncatingRemainder(dividingBy: 3600) / 60).rounded(.up))
        if hours == 0 { return "\(minutes)m" }
        if minutes == 60 { return "\(hours + 1)h" }
        return minutes > 0 ? "\(hours)h \(minutes)m" : "\(hours)h"
    }
}

struct TripCardModel {
    let headline: String
    let note: String
    let action: TripAction
    let totalLabel: String
    let canWithdraw: Bool
    let steps: [TripStep]

    init(booking: Booking, stay: TripStay?, reviews: BookingReviews? = nil, now: Date = .now) {
        let moments = Moments(booking: booking, stay: stay, reviews: reviews, now: now)
        let next = booking.isGuest ? moments.guestNext() : moments.hostNext()
        headline = next.headline
        note = next.note
        action = next.action
        totalLabel = booking.totalLabel
        canWithdraw = booking.isGuest
            && [.requested, .pending].contains(booking.status)
            && !Self.isConfirmingPayment(booking)
        steps = moments.steps()
    }

    static func isConfirmingPayment(_ booking: Booking) -> Bool {
        booking.status == .pending && ["processing", "succeeded"].contains(booking.paymentStatus ?? "")
    }
}

private struct Next {
    let headline: String
    let note: String
    let action: TripAction

    init(_ headline: String, _ note: String = "", _ action: TripAction = .none) {
        self.headline = headline
        self.note = note
        self.action = action
    }
}

private struct Moments {
    let booking: Booking
    let stay: TripStay?
    let reviews: BookingReviews?
    let now: Date

    private static let reviewStep = 4
    private static let stepCount = 5

    private func at(_ iso: String, _ stay: TripStay) -> String {
        Dates.moment(iso, timeZone: stay.timeZone)
    }

    private func reviewNext() -> Next {
        if reviews?.canReview == true {
            return booking.isGuest
                ? Next("How was your stay?", "", .review)
                : Next("How was \(booking.guest)?", "Other hosts see your rating.", .review)
        }
        if reviews?.mine != nil || reviews?.theirs != nil { return Next("Stay finished", "", .seeReviews) }
        return Next("Stay finished", "", booking.isGuest ? .rebook : .none)
    }

    func guestNext() -> Next {
        let host = booking.host
        switch booking.status {
        case .requested:
            return Next(
                "Waiting for \(host)",
                booking.paymentStatus == "authorized"
                    ? "Answer due in 12 hours, or by check-in if sooner. Card on hold, charged only if approved."
                    : "Confirming card hold. Charged only if approved."
            )
        case .pending:
            return TripCardModel.isConfirmingPayment(booking)
                ? Next("\(host) said yes", "Taking payment. Don’t pay again.")
                : Next("Pay to confirm", "\(host) approved these dates.", .pay)
        case .declined:
            let released = "Any card hold is released."
            let reason = booking.declineReason.flatMap { $0.isEmpty ? nil : $0 }
            let note = reason.map { "\(host) said: “\($0)”\n\n\(released)" } ?? released
            return Next("\(host) can not host these dates", note, .rebook)
        case .cancelled:
            return Next("Booking cancelled", "", .rebook)
        case .completed:
            return stay.map(guestStayNext) ?? reviewNext()
        case .confirmed:
            return stay.map(guestStayNext) ?? Next("You are booked")
        }
    }

    private func guestStayNext(_ stay: TripStay) -> Next {
        if stay.phase == "completed" { return reviewNext() }
        if stay.canCheckIn {
            return Next("Check-in is open", "", .checkIn)
        }
        if CheckoutWindow(stay: stay, isGuest: true, now: now) == .open {
            return Next("Time to check out", "Leave by \(at(stay.checkOutAt, stay)).", .checkout)
        }
        switch stay.phase {
        case "checked_out":
            return Next("You are checked out", "", .checkout)
        case "checked_in":
            return Next("Checked in", stay.checkOutOpensAt.map { "Checkout steps open \(at($0, stay))." } ?? "")
        case "arrival_ready", "check_in_open":
            return Next("Check-in soon", "Check-in is \(at(stay.checkInAt, stay)).")
        default:
            return Next(
                "You are booked",
                stay.arrival != nil
                    ? "Check-in is \(at(stay.checkInAt, stay))."
                    : "Entry details open \(at(stay.arrivalOpensAt, stay))."
            )
        }
    }

    func hostNext() -> Next {
        let guest = booking.guest
        switch booking.status {
        case .requested:
            return booking.paymentStatus == "authorized"
                ? Next(
                    "\(guest) wants to stay",
                    "Answer within 12 hours, or by check-in if sooner. Charged only if you approve."
                )
                : Next("\(guest) wants to stay", "Confirming card hold.")
        case .pending:
            return TripCardModel.isConfirmingPayment(booking)
                ? Next("Request approved", "Taking payment.")
                : Next("Waiting for payment")
        case .declined:
            return Next("Request denied", "Dates are open again.")
        case .cancelled:
            return Next("Booking cancelled")
        case .completed:
            return stay.map(hostStayNext) ?? reviewNext()
        case .confirmed:
            return stay.map(hostStayNext) ?? Next("Booked")
        }
    }

    private func hostStayNext(_ stay: TripStay) -> Next {
        let guest = booking.guest
        switch stay.phase {
        case "completed":
            return reviewNext()
        case "checked_out":
            return Next("\(guest) has left", "Review chore photos before review closes.")
        case "checked_in":
            return Next("\(guest) is staying", "Checkout is \(at(stay.checkOutAt, stay)).")
        case "check_in_open":
            return Next("Check-in is open", "\(guest) has not checked in yet.")
        case "arrival_ready":
            return Next("\(guest) arrives soon", "Check-in is \(at(stay.checkInAt, stay)).")
        default:
            return Next("Booked", "\(guest) arrives \(at(stay.checkInAt, stay)).")
        }
    }

    private var currentStep: Int {
        if booking.status == .requested || booking.status == .pending { return 1 }
        switch stay?.phase ?? (booking.status == .completed ? "completed" : "upcoming") {
        case "completed": return reviews?.mine != nil ? Self.stepCount : Self.reviewStep
        case "checked_out": return Self.reviewStep
        case "checked_in": return 3
        default: return 2
        }
    }

    private func approvalLabel(approved: Bool) -> String {
        if !booking.isGuest { return approved ? "You approved" : "Your answer" }
        return approved ? "\(booking.host) approved" : "\(booking.host) approves"
    }

    func steps() -> [TripStep] {
        if booking.status == .declined || booking.status == .cancelled { return [] }
        let current = currentStep
        let isWaiting = booking.status == .requested
        func moment(_ iso: String?, _ day: String) -> String {
            guard let stay, let iso else { return Dates.day(day) }
            return at(iso, stay)
        }
        let charged = "Card charged then."
        let rows: [(String, String, String)] = [
            ("request", booking.isGuest ? "Request sent" : "Request received", ""),
            ("approval", approvalLabel(approved: !isWaiting), isWaiting ? charged : ""),
            ("check_in", "Check-in", moment(stay?.checkInAt, booking.startsOn)),
            ("check_out", "Checkout", moment(stay?.checkOutAt, booking.endsOn)),
            ("review", "Review", ""),
        ]
        return rows.enumerated().map { index, row in
            TripStep(
                id: row.0,
                label: row.1,
                detail: row.2,
                state: index < current ? .done : index == current ? .now : .todo
            )
        }
    }
}
