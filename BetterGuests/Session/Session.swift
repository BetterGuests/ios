import ClerkKit
import Foundation
import Observation

struct SessionUser: Equatable, Sendable {
    let name: String
    let avatarURL: URL?
    let bio: String
    let work: String
    let lives: String
}

protocol SessionProvider: Sendable {
    var user: SessionUser? { get }
    func token() async -> String?
}

struct SignedOutSession: SessionProvider {
    var user: SessionUser? { nil }
    func token() async -> String? { nil }
}

#if DEBUG
struct SampleSession: SessionProvider {
    var user: SessionUser? {
        SessionUser(
            name: "Maya Okafor",
            avatarURL: nil,
            bio: "I travel light and leave places tidy.",
            work: "Product designer",
            lives: "Knoxville, Tennessee"
        )
    }

    func token() async -> String? { nil }
}
#endif

@MainActor
@Observable
final class SessionStore {
    var presentsAuth = false
    var problem: String?
    private var sample: (any SessionProvider)?

    var provider: any SessionProvider {
        if let sample { return sample }
        if ClerkSetup.isEnabled, let account = Clerk.shared.user {
            return ClerkSession(user: SessionUser(account))
        }
        return SignedOutSession()
    }

    var user: SessionUser? { provider.user }

    init(client: APIClient) {
        if LaunchOptions.flag("signedin") { useSampleAccount(client: client) }
    }

    func requestSignIn() {
        presentsAuth = true
    }

    func useSampleAccount(client: APIClient) {
        #if DEBUG
        if client.usesFixtures { sample = SampleSession() }
        #endif
    }

    func rememberSignedInUser() {
        guard ClerkSetup.isEnabled, let account = Clerk.shared.user,
              let remembered = RememberedUser(account) else { return }
        RememberedUser.write(remembered)
    }

    func signOut() {
        if sample != nil {
            sample = nil
            return
        }
        guard ClerkSetup.isEnabled else { return }
        Task {
            do {
                try await Clerk.shared.auth.signOut()
            } catch {
                problem = AuthCopy.describe(error)
            }
        }
    }
}
