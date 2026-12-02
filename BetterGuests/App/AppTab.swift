enum AppTab: String, Identifiable {
    case explore, wishlists, trips, messages, profile

    var id: String { rawValue }

    var label: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .explore: "magnifyingglass"
        case .trips: "calendar"
        case .messages: "bubble.left"
        case .wishlists: "bookmark"
        case .profile: "person"
        }
    }

    static let bar: [AppTab] = [.explore, .wishlists, .trips, .messages, .profile]
}
