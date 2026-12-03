import Foundation

struct GuestDiscount: Equatable, Sendable {
    let tier: String?
    let percent: Int
    let cents: Int

    init?(tier: String?, percent: Int?, cents: Int?) {
        guard let percent, percent > 0, let cents, cents > 0 else { return nil }
        self.tier = tier
        self.percent = percent
        self.cents = cents
    }

    var line: String { "\(GuestTier.discountName(tier)) (\(percent)%)" }

    var amount: String { "-" + Money.format(cents: cents) }
}

enum GuestTier {
    static func label(_ tier: String?) -> String? {
        guard let tier, !tier.isEmpty else { return nil }
        return tier.prefix(1).uppercased() + tier.dropFirst() + " guest"
    }

    static func discountName(_ tier: String?) -> String {
        "\(label(tier) ?? "Guest") discount"
    }

    static func tag(tier: String?, discount: GuestDiscount?) -> String? {
        let name = label(tier)
        guard let discount else { return name }
        return "\(name ?? "Guest") · \(discount.percent)% off"
    }
}
