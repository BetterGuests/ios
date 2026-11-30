import Foundation

enum TripAction: Equatable {
    case none, pay, checkIn, checkout, review, rebook
}

struct TripStep: Identifiable {
    enum State { case done, now, todo }

    let id: String
    let label: String
    let detail: String
    let state: State
}

struct TripCardModel {
    let headline: String
    let note: String
    let action: TripAction
    let totalLabel: String
    let canWithdraw: Bool
    let steps: [TripStep]

    init(booking: Booking, stay: TripStay?, now: Date = .now) {
        let next = Next.guest(booking: booking, stay: stay, now: now)
        headline = next.headline
        note = next.note
        action = next.action
        totalLabel = Self.totalLabel(booking)
        canWithdraw = [.requested, .pending].contains(booking.status) && !Self.isConfirmingPayment(booking)
        steps = Self.steps(booking: booking, stay: stay)
    }

    static func isConfirmingPayment(_ booking: Booking) -> Bool {
        booking.status == .pending && ["processing", "succeeded"].contains(booking.paymentStatus ?? "")
    }

    private static func totalLabel(_ booking: Booking) -> String {
        if booking.status == .cancelled || booking.status == .declined { return "Total" }
        switch booking.paymentStatus {
        case "succeeded": return "Total paid"
        case "authorized": return "Total on hold"
        default: return "Total"
        }
    }

    private static func currentStep(booking: Booking, stay: TripStay?) -> Int {
        if booking.status == .requested || booking.status == .pending { return 1 }
        switch stay?.phase ?? (booking.status == .completed ? "completed" : "upcoming") {
        case "completed", "checked_out": return 4
        case "checked_in": return 3
        default: return 2
        }
    }

    private static func steps(booking: Booking, stay: TripStay?) -> [TripStep] {
        if booking.status == .declined || booking.status == .cancelled { return [] }
        let current = currentStep(booking: booking, stay: stay)
        let waiting = booking.status == .requested
        func moment(_ iso: String?, _ day: String) -> String {
            guard let stay, let iso else { return Dates.day(day) }
            return Dates.moment(iso, timeZone: stay.timeZone)
        }
        let rows: [(String, String, String)] = [
            ("request", "Request sent", ""),
            ("approval", waiting ? "\(booking.host) approves" : "\(booking.host) approved", waiting ? "Your card is charged then." : ""),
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

private struct Next {
    let headline: String
    let note: String
    let action: TripAction

    init(_ headline: String, _ note: String = "", _ action: TripAction = .none) {
        self.headline = headline
        self.note = note
        self.action = action
    }

    static func guest(booking: Booking, stay: TripStay?, now: Date) -> Next {
        let host = booking.host
        switch booking.status {
        case .requested:
            return Next(
                "Waiting for \(host)",
                booking.paymentStatus == "authorized"
                    ? "They have 12 hours to answer, or until check-in if that is sooner. Your card is on hold and is charged only if they approve."
                    : "We are confirming the hold on your card. You are charged only if they approve."
            )
        case .pending:
            return TripCardModel.isConfirmingPayment(booking)
                ? Next("\(host) said yes", "We are taking your payment. You do not need to pay again.")
                : Next("Pay to confirm", "\(host) approved these dates.", .pay)
        case .declined:
            let released = "Any hold on your card is released. Try other dates."
            let note = booking.declineReason.map { "\(host) said: “\($0)”\n\n\(released)" } ?? released
            return Next("\(host) can not host these dates", note, .rebook)
        case .cancelled:
            return Next("Booking cancelled", "", .rebook)
        case .completed:
            return stay.map { underway(booking: booking, stay: $0, now: now) } ?? Next("Stay finished", "", .rebook)
        case .confirmed:
            return stay.map { underway(booking: booking, stay: $0, now: now) } ?? Next("You are booked")
        }
    }

    private static func underway(booking: Booking, stay: TripStay, now: Date) -> Next {
        let at: (String) -> String = { Dates.moment($0, timeZone: stay.timeZone) }
        if stay.phase == "completed" { return Next("Stay finished", "", .rebook) }
        if stay.canCheckIn {
            return Next("Check-in is open", "Tell \(booking.host) once you are inside.", .checkIn)
        }
        if stay.canCheckOut,
           let opens = stay.checkOutOpensAt.flatMap(Dates.instant),
           now >= opens, stay.phase != "checked_out" {
            return Next("Time to check out", "Leave by \(at(stay.checkOutAt)).", .checkout)
        }
        switch stay.phase {
        case "checked_out":
            return Next("You are checked out", "Finish the last steps and leave a review.", .checkout)
        case "checked_in":
            return Next("Enjoy your stay", stay.checkOutOpensAt.map { "Checkout steps open \(at($0))." } ?? "")
        case "arrival_ready", "check_in_open":
            return Next("Almost time", "Check-in is \(at(stay.checkInAt)).")
        default:
            return Next(
                "You are booked",
                stay.arrival != nil ? "Check-in is \(at(stay.checkInAt))." : "Entry details open \(at(stay.arrivalOpensAt))."
            )
        }
    }
}
