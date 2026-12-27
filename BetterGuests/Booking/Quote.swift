import Foundation

struct StayDates: Hashable, Sendable {
    let startsOn: String
    let endsOn: String
}

struct Quote: Decodable, Equatable, Sendable {
    struct Night: Decodable, Equatable, Sendable {
        let date: String
        let priceCents: Int
    }

    let nights: [Night]
    let stayCents: Int
    let totalCents: Int
    let minimumNights: Int
    let currency: String
    var stayBeforeDiscountCents: Int? = nil
    var guestTier: String? = nil
    var discountPercent: Int? = nil
    var discountCents: Int? = nil
    var directCheckout: Bool? = nil
    var paysHere: Bool? = nil

    var isDirectCheckout: Bool { directCheckout == true }
    var takesPayment: Bool { paysHere == true }

    var listedStayCents: Int { stayBeforeDiscountCents ?? stayCents }

    var discount: GuestDiscount? {
        GuestDiscount(tier: guestTier, percent: discountPercent, cents: discountCents)
    }

    var line: String {
        let price = nights.first?.priceCents ?? 0
        let isEven = nights.allSatisfy { $0.priceCents == price }
        return isEven
            ? StayLine.text(nightlyCents: price, stayCents: listedStayCents, nights: nights.count)
            : StayLine.count(nights.count)
    }
}

enum StayLine {
    static func count(_ nights: Int) -> String {
        "\(nights) \(nights == 1 ? "night" : "nights")"
    }

    static func text(nightlyCents: Int, stayCents: Int, nights: Int) -> String {
        guard nightlyCents * nights == stayCents else { return count(nights) }
        return "\(Money.format(cents: nightlyCents)) × \(count(nights))"
    }

    static func tooShort(nights: Int, minimum: Int) -> String? {
        guard nights > 0, nights < minimum else { return nil }
        return "This stay needs at least \(count(minimum))."
    }
}
