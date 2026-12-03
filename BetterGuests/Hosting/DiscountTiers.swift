import Foundation
import Observation

struct DiscountTier: Codable, Equatable, Identifiable, Sendable {
    let tier: String
    let label: String
    var percent: Int

    var id: String { tier }
}

struct DiscountTiers: Decodable, Equatable, Sendable {
    var tiers: [DiscountTier]
    let maxPercent: Int

    var problem: String? {
        guard tiers.allSatisfy({ (0...maxPercent).contains($0.percent) }) else {
            return "Use whole numbers from 0 to \(maxPercent)."
        }
        return nil
    }

    func percent(_ tier: String) -> Int { tiers.first { $0.tier == tier }?.percent ?? 0 }

    mutating func set(_ tier: String, to percent: Int) {
        guard let index = tiers.firstIndex(where: { $0.tier == tier }) else { return }
        tiers[index].percent = min(max(percent, 0), maxPercent)
    }

    func canRaise(_ tier: String) -> Bool { percent(tier) < maxPercent }

    func canLower(_ tier: String) -> Bool { percent(tier) > 0 }
}

struct DiscountTiersUpdate: Encodable {
    struct Entry: Encodable {
        let tier: String
        let percent: Int
    }

    let tiers: [Entry]

    init(_ tiers: DiscountTiers) {
        self.tiers = tiers.tiers.map { Entry(tier: $0.tier, percent: $0.percent) }
    }
}

extension MemberAPI {
    func discountTiers() async throws -> DiscountTiers {
        try await get("api/v1/hosting/discount-tiers", fixture: "fixture-discount-tiers", as: DiscountTiers.self)
    }

    func saveDiscountTiers(_ tiers: DiscountTiers) async throws -> DiscountTiers {
        try requireSignIn()
        if isSample { return tiers }
        return try await client.send(
            .put,
            "api/v1/hosting/discount-tiers",
            body: DiscountTiersUpdate(tiers),
            token: await session.token()
        )
    }
}

@MainActor
@Observable
final class DiscountTiersModel {
    private(set) var saved: DiscountTiers?
    var draft: DiscountTiers?
    private(set) var isLoading = true
    private(set) var isSaving = false
    var problem: String?

    private let api: MemberAPI

    init(api: MemberAPI) {
        self.api = api
    }

    var isChanged: Bool { draft != saved }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let loaded = try await api.discountTiers()
            saved = loaded
            draft = loaded
        } catch is CancellationError {
        } catch {
            problem = APIError.reason(for: error)
        }
    }

    func save() async {
        guard let draft, !isSaving else { return }
        if let found = draft.problem {
            problem = found
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            let reply = try await api.saveDiscountTiers(draft)
            saved = reply
            self.draft = reply
        } catch is CancellationError {
        } catch {
            problem = APIError.reason(for: error)
        }
    }
}
