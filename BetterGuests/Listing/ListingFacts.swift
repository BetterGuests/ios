enum AmenityStyle {
    private static let symbols: [(match: String, symbol: String)] = [
        ("wifi", "wifi"), ("parking", "parkingsign"), ("pool", "figure.pool.swim"),
        ("hot tub", "bathtub"), ("washer", "washer"), ("dryer", "dryer"), ("kitchen", "fork.knife"),
        ("bbq", "flame"), ("tv", "tv"), ("air", "air.conditioner.horizontal"), ("heat", "thermometer.sun"),
        ("first aid", "cross.case"), ("smoke", "sensor"), ("fire", "fire.extinguisher"), ("pet", "pawprint"),
    ]

    private static let highlighted = ["pool", "hot tub", "parking", "wifi", "pet"]
    private static let maximumHighlights = 3

    static func symbol(_ label: String) -> String {
        symbols.first { label.localizedCaseInsensitiveContains($0.match) }?.symbol ?? "checkmark"
    }

    static func highlights(_ labels: [String]) -> [String] {
        let found = highlighted.compactMap { wanted in labels.first { $0.localizedCaseInsensitiveContains(wanted) } }
        return Array(found.prefix(maximumHighlights))
    }
}

enum HouseRules {
    struct Line {
        let symbol: String
        let text: String
    }

    private static let safetyItems = [
        ("Smoke detector", "Smoke alarm"),
        ("Carbon monoxide detector", "Carbon monoxide alarm"),
        ("Fire extinguisher", "Fire extinguisher"),
        ("First aid kit", "First aid kit"),
    ]

    static func lines(for listing: Listing) -> [Line] {
        var lines = [
            Line(symbol: "arrow.right.to.line", text: "Check-in after \(Listing.clock(listing.checkInTime ?? "15:00"))"),
            Line(symbol: "arrow.left.to.line", text: "Checkout before \(Listing.clock(listing.checkOutTime ?? "11:00"))"),
        ]
        if let nights = listing.minimumNights, nights > 1 {
            lines.append(Line(symbol: "moon", text: "\(nights) night minimum"))
        }
        lines.append(Line(symbol: "person.2", text: "\(listing.maxGuests ?? 0) guests maximum"))
        lines += (listing.rules ?? []).map { Line(symbol: "info.circle", text: $0.title) }
        return lines
    }

    static func safetyFacts(_ amenities: [String]) -> [String] {
        safetyItems.filter { item in amenities.contains { $0.caseInsensitiveCompare(item.0) == .orderedSame } }.map(\.1)
    }
}
