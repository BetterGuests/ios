import Foundation
import Observation

private struct GuestDiscountReply: Decodable {
    let discounts: [String: Int]
}

extension MemberAPI {
    func listingDiscounts() async throws -> [String: Int] {
        try await get("api/v1/guest/listing-discounts", fixture: "", as: GuestDiscountReply.self).discounts
    }
}

@MainActor
@Observable
final class GuestDiscountStore {
    private var percents: [String: Int] = [:]

    func label(for listingID: String) -> String? {
        guard let percent = percents[listingID], percent > 0 else { return nil }
        return "\(percent)% off"
    }

    func load(using api: MemberAPI?) async {
        guard let api else {
            percents = [:]
            return
        }
        percents = (try? await api.listingDiscounts()) ?? [:]
    }
}
