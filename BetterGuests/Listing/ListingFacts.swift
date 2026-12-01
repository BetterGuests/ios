enum HouseRules {
    struct Line {
        let symbol: String
        let text: String
    }

    private static let petsAllowedRule = "Pets allowed"
    private static let quietHoursRule = "Quiet hours: 10:00 PM to 8:00 AM"

    private static let safetyItems = [
        ("Smoke detector", "Smoke alarm"),
        ("Carbon monoxide detector", "Carbon monoxide alarm"),
        ("Fire extinguisher", "Fire extinguisher"),
        ("First aid kit", "First aid kit"),
    ]

    static func lines(for listing: Listing) -> [Line] {
        let nights = listing.minimumNights ?? 1
        let titles = (listing.rules ?? []).map(\.title)
        let chosen = listing.rulesSet == true || !titles.isEmpty ? titles : [quietHoursRule]
        let petsAllowed = titles.contains(petsAllowedRule)
            || listing.amenityLabels.contains { $0.localizedCaseInsensitiveContains("pet") }
        let fixed = [
            Line(symbol: "arrow.right.to.line", text: "Check-in after \(Listing.clock(listing.checkInTime ?? "15:00"))"),
            Line(symbol: "arrow.left.to.line", text: "Checkout before \(Listing.clock(listing.checkOutTime ?? "11:00"))"),
            Line(symbol: "moon", text: "Minimum stay: \(nights) \(nights == 1 ? "night" : "nights")"),
            Line(symbol: "person.2", text: "\(listing.maxGuests ?? 0) guests maximum"),
            Line(symbol: "pawprint", text: petsAllowed ? "Pets allowed" : "No pets"),
        ]
        return fixed + chosen.filter { $0 != petsAllowedRule }.map { title in
            Line(symbol: title.hasPrefix("Quiet hours") ? "speaker.slash" : "checkmark", text: title)
        }
    }

    static func safetyFacts(_ amenities: [String]) -> [String] {
        safetyItems.filter { item in amenities.contains { $0.caseInsensitiveCompare(item.0) == .orderedSame } }.map(\.1)
    }
}
