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
    let canWithdraw: Bool
    let steps: [TripStep]

    init(booking: Booking, stay: TripStay?, reviews: BookingReviews? = nil, now: Date = .now) {
        let moments = Moments(booking: booking, stay: stay, reviews: reviews, now: now)
        let next = booking.isGuest ? moments.guestNext() : moments.hostNext()
        headline = next.headline
        note = next.note
        action = next.action
        canWithdraw = booking.isGuest && booking.isOpenRequest
        steps = moments.steps()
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
        paymentNext() ?? withPayment(bookingNext())
    }

    private func paymentNext() -> Next? {
        let host = booking.host
        switch booking.payment {
        case .finishPaying:
            return Next(
                "Finish paying",
                "Your dates are held for 30 minutes. Your card is charged only if \(host) accepts.",
                .pay
            )
        case .cardHeld:
            return Next(
                "Waiting for \(host)",
                "\(host) has 12 hours to answer, or until check-in if sooner. Your card is held, not charged."
            )
        case .charging:
            return Next("\(host) accepted", "We are charging your card now.")
        case .failed:
            return Next("Your payment did not go through", "You were not charged, and this booking is off.", .rebook)
        case .notFinished:
            return Next("Payment not finished", "You were not charged. The dates are open again.", .rebook)
        case .paid, .releasingHold, .holdReleased, .refundDue, .unknown, nil:
            return nil
        }
    }

    private func withPayment(_ next: Next) -> Next {
        let added: String?
        switch booking.payment {
        case .paid: added = booking.status == .confirmed && next.action == .none ? "Paid." : nil
        case .releasingHold: added = "You are not charged. We are releasing the hold on your card."
        case .holdReleased:
            added = "You are not charged. We released the hold. Your bank can take a few days to show it."
        case .refundDue: added = "Your card was charged after the booking ended. You get all of it back."
        default: added = nil
        }
        guard let added else { return next }
        let note = [added, next.note].filter { !$0.isEmpty }.joined(separator: " ")
        return Next(next.headline, note, next.action)
    }

    private func bookingNext() -> Next {
        let host = booking.host
        switch booking.status {
        case .awaitingPayment:
            return Next("Finish paying", "", .pay)
        case .requested:
            return Next("Waiting for \(host)", "Answer due in 12 hours, or by check-in if sooner.")
        case .declined:
            let reason = booking.declineReason.flatMap { $0.isEmpty ? nil : $0 }
            let note = reason.map { "\(host) said: “\($0)”" } ?? ""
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
        case .awaitingPayment, .requested:
            return Next("\(guest) wants to stay", "Answer within 12 hours, or by check-in if sooner.")
        case .declined:
            return Next("Request denied", "Dates are open again.")
        case .cancelled:
            return Next("Booking cancelled", booking.payment == .failed ? "\(guest)’s payment did not go through." : "")
        case .completed:
            return stay.map(hostStayNext) ?? reviewNext()
        case .confirmed:
            if booking.payment == .charging {
                return Next("Payment pending", "We are charging \(guest)’s card. We will tell you when it is paid.")
            }
            return stay.map(hostStayNext) ?? Next("Booked")
        }
    }

    private func hostStayNext(_ stay: TripStay) -> Next {
        let guest = booking.guest
        switch stay.phase {
        case "completed":
            return reviewNext()
        case "checked_out":
            return Next("\(guest) has left", "")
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
        if booking.status == .awaitingPayment { return 0 }
        if booking.status == .requested { return 1 }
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
        let isPaying = booking.status == .awaitingPayment
        let isWaiting = booking.isOpenRequest
        let asked = booking.isGuest ? "Request sent" : "Request received"
        func moment(_ iso: String?, _ day: String) -> String {
            guard let stay, let iso else { return Dates.day(day) }
            return at(iso, stay)
        }
        let rows: [(String, String, String)] = [
            ("request", isPaying ? "Finish paying" : asked, ""),
            ("approval", approvalLabel(approved: !isWaiting), ""),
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
