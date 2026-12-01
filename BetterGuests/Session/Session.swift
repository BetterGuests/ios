import ClerkKit
import Foundation
import Observation

struct SessionUser: Equatable, Sendable {
    var firstName: String
    var lastName: String
    let avatarURL: URL?
    var bio: String
    var work: String
    var lives: String

    var name: String {
        let full = [firstName, lastName].filter { !$0.isEmpty }.joined(separator: " ")
        return full.isEmpty ? "Guest" : full
    }

    var shortName: String { firstName.isEmpty ? name : firstName }
}

struct ProfileEdit: Equatable, Sendable {
    static let bioLimit = 240
    static let detailLimit = 80

    var firstName: String
    var lastName: String
    var bio: String
    var work: String
    var lives: String

    init(_ user: SessionUser) {
        firstName = user.firstName
        lastName = user.lastName
        bio = user.bio
        work = user.work
        lives = user.lives
    }

    var cleaned: ProfileEdit {
        var copy = self
        copy.firstName = Self.clean(firstName)
        copy.lastName = Self.clean(lastName)
        copy.bio = String(Self.clean(bio).prefix(Self.bioLimit))
        copy.work = String(Self.clean(work).prefix(Self.detailLimit))
        copy.lives = String(Self.clean(lives).prefix(Self.detailLimit))
        return copy
    }

    var hasBothNames: Bool { !cleaned.firstName.isEmpty && !cleaned.lastName.isEmpty }

    func applied(to user: SessionUser) -> SessionUser {
        var copy = user
        copy.firstName = firstName
        copy.lastName = lastName
        copy.bio = bio
        copy.work = work
        copy.lives = lives
        return copy
    }

    private static func clean(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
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
    var user: SessionUser? = SessionUser(
        firstName: "Maya",
        lastName: "Okafor",
        avatarURL: nil,
        bio: "I travel light and leave places tidy.",
        work: "Product designer",
        lives: "Knoxville, Tennessee"
    )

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

    func saveProfile(_ edit: ProfileEdit) async throws {
        let cleaned = edit.cleaned
        #if DEBUG
        if let current = sample?.user {
            sample = SampleSession(user: cleaned.applied(to: current))
            return
        }
        #endif
        guard ClerkSetup.isEnabled, let account = Clerk.shared.user else { throw APIError.signedOut }
        try await ClerkSession.save(cleaned, to: account)
    }

    func savePhoto(_ jpeg: Data) async throws {
        #if DEBUG
        if sample != nil { return }
        #endif
        guard ClerkSetup.isEnabled, let account = Clerk.shared.user else { throw APIError.signedOut }
        try await ClerkSession.setPhoto(jpeg, on: account)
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
                problem = nil
                await Task.yield()
                problem = AuthCopy.describe(error)
            }
        }
    }
}
