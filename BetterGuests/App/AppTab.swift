enum AppTab: String, Identifiable {
    case explore, trips, messages, hosting, profile

    var id: String { rawValue }

    var label: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .explore: "magnifyingglass"
        case .trips: "calendar"
        case .messages: "bubble.left"
        case .hosting: "house"
        case .profile: "person"
        }
    }

    static func visible(hosting: Bool) -> [AppTab] {
        [.explore, .trips, .messages] + (hosting ? [.hosting] : []) + [.profile]
    }
}
