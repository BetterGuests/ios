import Foundation

protocol WishlistService: Sendable {
    func wishlists() async throws -> [Wishlist]
    func send(_ change: WishlistChange) async throws
}

private struct StayDraft: Encodable {
    let listingId: String
    let savedAt: String?
}

private struct WishlistDraft: Encodable {
    let name: String
    let createdAt: String?
    let stays: [StayDraft]

    init(_ list: Wishlist) {
        name = list.name
        createdAt = list.createdAt
        stays = list.stays.map { StayDraft(listingId: $0.listingId, savedAt: $0.savedAt) }
    }
}

private struct RenameDraft: Encodable {
    let name: String
}

private struct AddStayDraft: Encodable {
    let savedAt: String?
}

extension MemberAPI: WishlistService {
    func wishlists() async throws -> [Wishlist] {
        try await get("api/v1/wishlists", fixture: "fixture-wishlists", as: WishlistList.self).wishlists
    }

    func send(_ change: WishlistChange) async throws {
        try requireSignIn()
        if isSample { return }
        let token = await session.token()
        switch change {
        case .create(let list), .restoreList(let list, _):
            try await client.send(.put, Self.path(list.id), body: WishlistDraft(list), token: token)
        case .rename(let id, let name):
            try await client.send(.patch, Self.path(id), body: RenameDraft(name: name), token: token)
        case .delete(let id):
            try await client.send(.delete, Self.path(id), token: token)
        case .add(let listID, let stay), .restoreStay(let listID, let stay, _):
            try await client.send(
                .put, Self.path(listID, listing: stay.listingId), body: AddStayDraft(savedAt: stay.savedAt), token: token
            )
        case .remove(let listID, let listingID):
            try await client.send(.delete, Self.path(listID, listing: listingID), token: token)
        case .removeEverywhere(let listingID):
            try await client.send(.delete, "api/v1/wishlists/listings/\(listingID)", token: token)
        }
    }

    private static func path(_ listID: String, listing: String? = nil) -> String {
        let list = "api/v1/wishlists/\(listID)"
        return listing.map { "\(list)/listings/\($0)" } ?? list
    }
}
