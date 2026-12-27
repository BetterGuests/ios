import Foundation

struct BookingList: Decodable {
    let bookings: [Booking]
}

enum PaymentState: String, Decodable {
    case finishPaying = "finish_paying"
    case cardHeld = "card_held"
    case charging, paid, failed
    case releasingHold = "releasing_hold"
    case holdReleased = "hold_released"
    case notFinished = "not_finished"
    case refundDue = "refund_due"
    case unknown

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = PaymentState(rawValue: value) ?? .unknown
    }
}

enum BookingStatus: String, Decodable {
    case awaitingPayment = "awaiting_payment"
    case requested, declined, confirmed, cancelled, completed

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = BookingStatus(rawValue: value) ?? .requested
    }

    var tripLabel: String {
        switch self {
        case .awaitingPayment: "Finish paying"
        case .requested: "Waiting for the host"
        case .confirmed: "Confirmed"
        case .completed: "Finished"
        case .declined: "Declined"
        case .cancelled: "Canceled"
        }
    }
}

struct Booking: Decodable, Identifiable, Hashable {
    let id: String
    let listingId: String
    var status: BookingStatus
    let role: String
    let startsOn: String
    let endsOn: String
    let nights: Int
    let nightlyPriceCents: Int
    let stayCents: Int?
    let totalCents: Int
    let listingTitle: String
    let listingCity: String?
    let listingRegion: String?
    let hostName: String?
    let guestName: String?
    var declineReason: String?
    var discountPercent: Int? = nil
    var discountCents: Int? = nil
    var stayBeforeDiscountCents: Int? = nil
    var guestTier: String? = nil
    var payment: PaymentState? = nil

    var isPaidPlace: Bool { payment != nil }
    var isOpenRequest: Bool { [.awaitingPayment, .requested].contains(status) }
    var statusLabel: String {
        status == .confirmed && payment == .charging ? "Payment pending" : status.tripLabel
    }
    var discount: GuestDiscount? {
        GuestDiscount(tier: guestTier, percent: discountPercent, cents: discountCents)
    }
    var listedStayCents: Int { stayBeforeDiscountCents ?? stayAmountCents }
    var stayAmountCents: Int { stayCents ?? nightlyPriceCents * nights }
    var stayLine: String {
        StayLine.text(nightlyCents: nightlyPriceCents, stayCents: listedStayCents, nights: nights)
    }
    var confirmationCode: String { String(id.prefix(8)).uppercased() }
    var isGuest: Bool { role != "host" }
    var host: String { hostName ?? "Your host" }
    var guest: String { guestName ?? "Your guest" }
    var place: String {
        [listingCity, listingRegion].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
    var dateRange: String { "\(Dates.day(startsOn)) to \(Dates.day(endsOn))" }
    var isOpen: Bool { isOpenRequest || status == .confirmed }
    var showsStaySheet: Bool { isGuest && [.confirmed, .completed].contains(status) }
}

struct TripGroups {
    let now: [Booking]
    let upcoming: [Booking]
    let past: [Booking]
    let cancelled: [Booking]

    init(_ bookings: [Booking], today: String = Dates.today()) {
        let mine = bookings.filter(\.isGuest)
        let open = mine.filter { $0.isOpen && String($0.endsOn.prefix(10)) >= today }
        let underway: (Booking) -> Bool = { $0.status == .confirmed && String($0.startsOn.prefix(10)) <= today }
        now = open.filter(underway).sorted { $0.startsOn < $1.startsOn }
        upcoming = open.filter { !underway($0) }.sorted { $0.startsOn < $1.startsOn }
        past = mine
            .filter { !open.contains($0) && $0.status != .cancelled }
            .sorted { $0.endsOn > $1.endsOn }
        cancelled = mine
            .filter { $0.status == .cancelled }
            .sorted { $0.startsOn > $1.startsOn }
    }
}

struct TripStay: Decodable {
    struct Arrival: Decodable {
        let entryInstructions: String?
        let entryCode: String?
        let wifiName: String?
        let wifiPassword: String?
        let checkoutInstructions: String?
    }

    struct Address: Decodable {
        let line1: String?
        let line2: String?
        let city: String?
        let region: String?
        let postalCode: String?

        var lines: [String] {
            let locality = [city, [region, postalCode].compactMap { $0 }.joined(separator: " ")]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
                .joined(separator: ", ")
            return [line1, line2, locality].compactMap { $0 }.filter { !$0.isEmpty }
        }
    }

    let bookingId: String
    var role: String? = nil
    var phase: String
    let checkInAt: String
    let checkOutAt: String
    let arrivalOpensAt: String
    let checkOutOpensAt: String?
    let timeZone: String
    var canCheckIn: Bool
    var canCheckOut: Bool
    let arrival: Arrival?
    let address: Address?

    func moved(_ step: StayMove) -> TripStay {
        var copy = self
        copy.phase = step == .checkIn ? "checked_in" : "checked_out"
        copy.canCheckIn = false
        copy.canCheckOut = step == .checkIn
        return copy
    }
}

enum StayPayload: Decodable {
    case one(TripStay)
    case many([TripStay])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let list = try? container.decode([TripStay].self) {
            self = .many(list)
        } else {
            self = .one(try container.decode(TripStay.self))
        }
    }

    func match(bookingID: String) -> TripStay? {
        switch self {
        case .one(let stay): stay
        case .many(let stays): stays.first { $0.bookingId == bookingID }
        }
    }
}
