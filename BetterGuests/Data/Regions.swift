import Foundation

struct RegionGroup: Identifiable {
    let name: String
    let title: String
    let listings: [Listing]

    var id: String { name }
}

enum Regions {
    private static let titles: [(name: String, title: String)] = [
        ("West Coast", "Stays on the West Coast"),
        ("Midwest", "Stays in the Midwest"),
        ("East Coast", "Stays on the East Coast"),
        ("More places", "More places to stay"),
    ]

    private static let states: [String: [(String, String)]] = [
        "West Coast": [
            ("AK", "Alaska"),
            ("AZ", "Arizona"),
            ("CA", "California"),
            ("CO", "Colorado"),
            ("HI", "Hawaii"),
            ("ID", "Idaho"),
            ("MT", "Montana"),
            ("NV", "Nevada"),
            ("NM", "New Mexico"),
            ("OR", "Oregon"),
            ("UT", "Utah"),
            ("WA", "Washington"),
            ("WY", "Wyoming"),
        ],
        "Midwest": [
            ("IL", "Illinois"),
            ("IN", "Indiana"),
            ("IA", "Iowa"),
            ("KS", "Kansas"),
            ("MI", "Michigan"),
            ("MN", "Minnesota"),
            ("MO", "Missouri"),
            ("NE", "Nebraska"),
            ("ND", "North Dakota"),
            ("OH", "Ohio"),
            ("SD", "South Dakota"),
            ("WI", "Wisconsin"),
        ],
        "East Coast": [
            ("AL", "Alabama"),
            ("AR", "Arkansas"),
            ("CT", "Connecticut"),
            ("DE", "Delaware"),
            ("DC", "District of Columbia"),
            ("FL", "Florida"),
            ("GA", "Georgia"),
            ("KY", "Kentucky"),
            ("LA", "Louisiana"),
            ("ME", "Maine"),
            ("MD", "Maryland"),
            ("MA", "Massachusetts"),
            ("MS", "Mississippi"),
            ("NH", "New Hampshire"),
            ("NJ", "New Jersey"),
            ("NY", "New York"),
            ("NC", "North Carolina"),
            ("OK", "Oklahoma"),
            ("PA", "Pennsylvania"),
            ("RI", "Rhode Island"),
            ("SC", "South Carolina"),
            ("TN", "Tennessee"),
            ("TX", "Texas"),
            ("VT", "Vermont"),
            ("VA", "Virginia"),
            ("WV", "West Virginia"),
        ],
    ]

    private static let other = "More places"

    private static let regionByState: [String: String] = {
        var table: [String: String] = [:]
        for (region, pairs) in states {
            for (code, name) in pairs {
                table[code.lowercased()] = region
                table[name.lowercased()] = region
            }
        }
        return table
    }()

    static func name(for listing: Listing) -> String {
        let state = (listing.location.region ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        return regionByState[state] ?? other
    }

    static func group(_ listings: [Listing]) -> [RegionGroup] {
        titles.compactMap { entry in
            let matches = listings.filter { name(for: $0) == entry.name }
            return matches.isEmpty ? nil : RegionGroup(name: entry.name, title: entry.title, listings: matches)
        }
    }
}
