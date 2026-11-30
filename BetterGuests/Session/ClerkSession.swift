import ClerkKit
import Foundation

@MainActor
enum ClerkSetup {
    private(set) static var isEnabled = false

    static func configure() {
        let value = Bundle.main.object(forInfoDictionaryKey: "BGClerkPublishableKey") as? String ?? ""
        guard !isEnabled, accepts(value) else { return }
        Clerk.configure(publishableKey: value, options: .init(telemetryEnabled: false))
        isEnabled = true
    }

    private static func accepts(_ key: String) -> Bool {
        #if DEBUG
        return key.hasPrefix("pk_test_") || key.hasPrefix("pk_live_")
        #else
        return key.hasPrefix("pk_live_")
        #endif
    }
}

struct ClerkSession: SessionProvider {
    let user: SessionUser?

    func token() async -> String? {
        try? await Clerk.shared.auth.getToken()
    }
}

extension SessionUser {
    private static let bioLimit = 240
    private static let detailLimit = 80

    @MainActor
    init(_ account: User) {
        let fullName = [account.firstName, account.lastName]
            .compactMap { $0?.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let profile = account.unsafeMetadata?["profile"]

        func detail(_ key: String, limit: Int) -> String {
            String((profile?[key]?.stringValue ?? "").prefix(limit))
        }

        self.init(
            name: fullName.isEmpty ? "Guest" : fullName,
            avatarURL: account.hasImage ? URL(string: account.imageUrl) : nil,
            bio: detail("bio", limit: Self.bioLimit),
            work: detail("work", limit: Self.detailLimit),
            lives: detail("lives", limit: Self.detailLimit)
        )
    }
}

struct RememberedUser: Codable, Equatable {
    let firstName: String
    let avatarURL: URL?
    let email: String

    private static let storageKey = "bg.auth.remembered"

    var maskedEmail: String { Self.mask(email) }

    static func mask(_ email: String) -> String {
        guard let at = email.lastIndex(of: "@"), at != email.startIndex else { return email }
        return "\(email.prefix(1))•••\(email[at...])"
    }

    static func read() -> RememberedUser? {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return nil }
        return try? JSONDecoder().decode(RememberedUser.self, from: data)
    }

    static func write(_ remembered: RememberedUser) {
        guard let data = try? JSONEncoder().encode(remembered) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: storageKey)
    }
}

extension RememberedUser {
    @MainActor
    init?(_ account: User) {
        guard let email = account.primaryEmailAddress?.emailAddress else { return nil }
        self.init(
            firstName: (account.firstName ?? "").trimmingCharacters(in: .whitespaces),
            avatarURL: account.hasImage ? URL(string: account.imageUrl) : nil,
            email: email
        )
    }
}
