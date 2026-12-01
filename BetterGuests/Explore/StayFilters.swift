import Foundation

enum StayCategory: String, CaseIterable {
    case any, room, house, unique

    var label: String { rawValue.capitalized }
}

enum FilterAmenity: String, CaseIterable, Identifiable {
    case parking
    case pets
    case wifi
    case pool

    var id: String { rawValue }

    var label: String {
        switch self {
        case .parking: "Free parking"
        case .pets: "Pets allowed"
        case .wifi: "Fast wifi"
        case .pool: "Pool"
        }
    }

    var imageName: String { "filter-\(rawValue).webp" }

    func isOffered(by listing: Listing) -> Bool {
        let keys = listing.amenities ?? []
        switch self {
        case .parking: return keys.contains { $0.contains("parking") }
        case .pets: return listing.allowsPets || keys.contains("pets_allowed")
        case .wifi: return keys.contains { $0.contains("wifi") }
        case .pool: return keys.contains { $0.contains("pool") }
        }
    }
}

struct StayFilters: Equatable {
    static let priceLimit = 1000
    static let priceStep = 50
    static let maximumGuests = 12

    var guests = 1
    private(set) var minimumNightly = 0
    private(set) var maximumNightly = priceLimit
    var category = StayCategory.any
    var amenities: Set<FilterAmenity> = []

    var activeCount: Int {
        let untouched = StayFilters()
        return [
            guests != untouched.guests,
            minimumNightly != untouched.minimumNightly || maximumNightly != untouched.maximumNightly,
            category != untouched.category,
            !amenities.isEmpty,
        ].filter { $0 }.count
    }

    mutating func setMinimumNightly(_ value: Int) {
        minimumNightly = max(0, min(value, maximumNightly - Self.priceStep))
    }

    mutating func setMaximumNightly(_ value: Int) {
        maximumNightly = min(Self.priceLimit, max(value, minimumNightly + Self.priceStep))
    }

    static func price(from origin: Int, dragged share: Double) -> Int {
        let steps = (share * Double(priceLimit / priceStep)).rounded()
        return origin + Int(steps) * priceStep
    }

    mutating func toggle(_ amenity: FilterAmenity) {
        amenities.formSymmetricDifference([amenity])
    }

    func includesPrice(from lower: Int, to upper: Int) -> Bool {
        lower >= minimumNightly && upper <= maximumNightly
    }

    func matches(_ listing: Listing) -> Bool {
        let nightly = listing.wholeDollarNightly
        return (guests <= 1 || (listing.maxGuests ?? 0) >= guests)
            && nightly >= minimumNightly
            && (nightly <= maximumNightly || maximumNightly >= Self.priceLimit)
            && (category == .any || listing.category == category)
            && amenities.allSatisfy { $0.isOffered(by: listing) }
    }
}

extension Listing {
    var wholeDollarNightly: Int {
        ((price?.nightlyCents ?? 0) + 50) / 100
    }

    var category: StayCategory {
        if let type, !type.isEmpty, type != "entire_place" { return .room }
        return propertyType == "unique" ? .unique : .house
    }
}
