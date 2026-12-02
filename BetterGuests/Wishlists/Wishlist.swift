import Foundation

enum WishlistRules {
    static let nameMax = 50
    static let listsMax = 100
    static let staysMax = 500

    static func cleanName(_ raw: String) -> String {
        let printable = raw.unicodeScalars.filter { scalar in
            !(scalar.properties.generalCategory == .control && !scalar.properties.isWhitespace)
        }
        let collapsed = String(String.UnicodeScalarView(printable))
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        return String(collapsed.prefix(nameMax)).trimmingCharacters(in: .whitespaces)
    }
}

struct SavedStay: Decodable, Equatable, Sendable {
    let listingId: String
    var savedAt: String?
    var available: Bool

    init(listingId: String, savedAt: String? = nil, available: Bool = true) {
        self.listingId = listingId
        self.savedAt = savedAt
        self.available = available
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        listingId = try values.decode(String.self, forKey: .listingId)
        savedAt = try values.decodeIfPresent(String.self, forKey: .savedAt)
        available = try values.decodeIfPresent(Bool.self, forKey: .available) ?? true
    }

    private enum CodingKeys: String, CodingKey {
        case listingId, savedAt, available
    }
}

struct Wishlist: Decodable, Identifiable, Equatable, Sendable {
    let id: String
    var name: String
    var createdAt: String?
    var stays: [SavedStay]

    var listingIds: [String] { stays.map(\.listingId) }

    init(id: String, name: String, createdAt: String? = nil, stays: [SavedStay] = []) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.stays = stays
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt)
        stays = try values.decodeIfPresent([SavedStay].self, forKey: .stays) ?? []
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, createdAt, stays
    }

    func contains(_ listingID: String) -> Bool {
        stays.contains { $0.listingId == listingID }
    }
}

struct WishlistList: Decodable {
    let wishlists: [Wishlist]

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        wishlists = try values.decodeIfPresent([Wishlist].self, forKey: .wishlists) ?? []
    }

    private enum CodingKeys: String, CodingKey {
        case wishlists
    }
}

enum WishlistChange: Equatable, Sendable {
    case create(Wishlist)
    case restoreList(Wishlist, at: Int)
    case rename(id: String, name: String)
    case delete(id: String)
    case add(listID: String, stay: SavedStay)
    case remove(listID: String, listingID: String)
    case restoreStay(listID: String, stay: SavedStay, at: Int)
    case removeEverywhere(listingID: String)
}

extension Array where Element == Wishlist {
    func applying(_ change: WishlistChange) -> [Wishlist] {
        switch change {
        case .create(let list):
            return contains { $0.id == list.id } ? self : [list] + self
        case .restoreList(let list, let index):
            guard !contains(where: { $0.id == list.id }) else { return self }
            var copy = self
            copy.insert(list, at: Swift.min(Swift.max(index, 0), copy.count))
            return copy
        case .rename(let id, let name):
            return changing(id) { $0.name = name }
        case .delete(let id):
            return filter { $0.id != id }
        case .add(let listID, let stay):
            return changing(listID) { list in
                if !list.contains(stay.listingId) { list.stays.append(stay) }
            }
        case .remove(let listID, let listingID):
            return changing(listID) { $0.stays.removeAll { $0.listingId == listingID } }
        case .restoreStay(let listID, let stay, let index):
            return changing(listID) { list in
                guard !list.contains(stay.listingId) else { return }
                list.stays.insert(stay, at: Swift.min(Swift.max(index, 0), list.stays.count))
            }
        case .removeEverywhere(let listingID):
            return map { list in
                var copy = list
                copy.stays.removeAll { $0.listingId == listingID }
                return copy
            }
        }
    }

    private func changing(_ id: String, _ edit: (inout Wishlist) -> Void) -> [Wishlist] {
        map { list in
            guard list.id == id else { return list }
            var copy = list
            edit(&copy)
            return copy
        }
    }
}

enum WishlistCover {
    static let collageMinimum = 4

    static func photos(of list: Wishlist, photo: (String) -> URL?) -> [URL] {
        let found = list.listingIds.compactMap(photo)
        if found.count >= collageMinimum { return Array(found.prefix(collageMinimum)) }
        return Array(found.prefix(1))
    }
}

enum WishlistCopy {
    static let nameMissing = "Give your wishlist a name."
    static let notLoaded = "Wishlists did not load. Try again."
    static let listLimit = "You can keep up to 100 wishlists."
    static let listFull = "A wishlist can hold up to 500 stays."
    static let listGone = "That wishlist was deleted."
    static let stayGone = "That stay can no longer be saved."

    private static let refusals: [String: String] = [
        "wishlist_limit": listLimit,
        "wishlist_full": listFull,
        "wishlist_not_found": listGone,
        "listing_not_found": stayGone,
        "invalid_wishlist_name": nameMissing,
    ]

    static func reason(for error: any Error) -> String {
        if let code = (error as? APIError)?.code, let refusal = refusals[code] { return refusal }
        return APIError.reason(for: error)
    }
}
