import AuthenticationServices
import BetterGuestsUI
import ClerkKit
import Foundation
import Observation

enum AuthStep: String {
    case welcome, choose, code, name

    var title: String {
        switch self {
        case .welcome: "Log in"
        case .choose: "Log in or sign up"
        case .code: "Confirm it’s you"
        case .name: "Finish your account"
        }
    }
}

enum AuthTask: Equatable {
    case identify, verify, resend, saveName
    case provider(BGProvider)
}

@MainActor
@Observable
final class AuthModel {
    static let codeLength = 6
    static let codeLifetimeMinutes = 10
    private static let resendCooldown: TimeInterval = 30

    private enum Verification {
        case signIn(SignIn)
        case signUp(SignUp)
    }

    private(set) var step: AuthStep
    private(set) var busy: AuthTask?
    private(set) var remembered: RememberedUser?
    private(set) var sentTo = ""
    private(set) var resendReadyAt = Date.distantPast
    private(set) var isFinished = false
    var email = "" {
        didSet { emailError = nil }
    }
    var emailError: String?
    var code = "" {
        didSet { if !code.isEmpty { codeError = nil } }
    }
    var codeError: String?
    var firstName = ""
    var lastName = ""
    var problem: String? {
        didSet { if let problem { BGErrorToast.show(problem) } }
    }

    private var verification: Verification?

    init() {
        let stored = RememberedUser.read()
        remembered = stored
        step = stored == nil ? .choose : .welcome
        #if DEBUG
        applyPreview()
        #endif
    }

    var isReady: Bool { ClerkSetup.isEnabled && Clerk.shared.isLoaded }

    var isWorking: Bool { busy != nil }

    var validEmail: String? { AuthCopy.normalizedEmail(email) }

    func secondsUntilResend(at now: Date) -> Int {
        max(0, Int(resendReadyAt.timeIntervalSince(now).rounded(.up)))
    }

    func validateEmailAfterEditing() {
        let hasText = !email.trimmingCharacters(in: .whitespaces).isEmpty
        if hasText && validEmail == nil { emailError = AuthCopy.invalidEmail }
    }

    func submitEmail() async {
        guard let address = validEmail else {
            emailError = AuthCopy.invalidEmail
            return
        }
        await perform(.identify) { try await self.sendCode(to: address) }
    }

    func continueRemembered() async {
        guard let address = remembered?.email else { return }
        await perform(.identify) { try await self.sendCode(to: address) }
        if step == .welcome { step = .choose }
    }

    func forgetRemembered() {
        RememberedUser.clear()
        remembered = nil
        step = .choose
    }

    func back() {
        verification = nil
        code = ""
        codeError = nil
        problem = nil
        step = .choose
    }

    func verify(_ entered: String) async {
        guard let current = verification else { return }
        await perform(.verify) {
            switch current {
            case .signIn(let signIn):
                let result = try await signIn.verifyCode(entered)
                guard result.status == .complete else { return self.problem = AuthCopy.extraStep }
                try await self.activate(result.createdSessionId)
            case .signUp(let signUp):
                let result = try await signUp.verifyEmailCode(entered)
                guard result.status == .complete else { return self.problem = AuthCopy.signUpIncomplete }
                try await self.activate(result.createdSessionId)
            }
        } onFailure: { message in
            self.code = ""
            self.codeError = message
        }
    }

    func resend() async {
        guard let current = verification, secondsUntilResend(at: .now) == 0 else { return }
        codeError = nil
        await perform(.resend) {
            switch current {
            case .signIn(let signIn): self.verification = .signIn(try await signIn.sendEmailCode())
            case .signUp(let signUp): self.verification = .signUp(try await signUp.sendEmailCode())
            }
            self.code = ""
            self.startCooldown()
        }
    }

    func signIn(with provider: BGProvider) async {
        await perform(.provider(provider)) {
            let result: TransferFlowResult
            if provider == .apple {
                result = try await Clerk.shared.auth.signInWithApple()
            } else {
                result = try await Clerk.shared.auth.signInWithOAuth(provider: provider.oauth)
            }
            switch result {
            case .signIn(let signIn):
                guard signIn.status == .complete else { return self.problem = AuthCopy.extraStep }
                try await self.activate(signIn.createdSessionId)
            case .signUp(let signUp):
                guard signUp.status == .complete else { return self.problem = AuthCopy.signUpIncomplete }
                try await self.activate(signUp.createdSessionId)
            }
        }
    }

    func saveName() async {
        let first = firstName.trimmingCharacters(in: .whitespaces)
        let last = lastName.trimmingCharacters(in: .whitespaces)
        guard !first.isEmpty, !last.isEmpty else {
            problem = AuthCopy.missingName
            return
        }
        await perform(.saveName) {
            guard let account = Clerk.shared.user else { return self.problem = AuthCopy.nameNotSaved }
            _ = try await account.update(.init(firstName: first, lastName: last))
            self.isFinished = true
        }
    }

    func signedInUserChanged() {
        guard ClerkSetup.isEnabled, let account = Clerk.shared.user, step != .name else { return }
        if let known = RememberedUser(account) { RememberedUser.write(known) }
        firstName = account.firstName ?? ""
        lastName = account.lastName ?? ""
        let isNameMissing = [firstName, lastName].contains {
            $0.trimmingCharacters(in: .whitespaces).isEmpty
        }
        problem = nil
        if isNameMissing {
            step = .name
        } else {
            isFinished = true
        }
    }

    private func sendCode(to address: String) async throws {
        do {
            let signIn = try await Clerk.shared.auth.signInWithEmailCode(emailAddress: address)
            verification = .signIn(signIn)
        } catch let error as ClerkAPIError where error.code == "form_identifier_not_found" {
            let signUp = try await Clerk.shared.auth.signUp(emailAddress: address)
            verification = .signUp(try await signUp.sendEmailCode())
        }
        sentTo = RememberedUser.mask(address)
        code = ""
        codeError = nil
        step = .code
        startCooldown()
    }

    private func activate(_ sessionID: String?) async throws {
        if let sessionID, Clerk.shared.session?.id != sessionID {
            try await Clerk.shared.auth.setActive(sessionId: sessionID)
        }
        signedInUserChanged()
    }

    private func startCooldown() {
        resendReadyAt = Date.now.addingTimeInterval(Self.resendCooldown)
    }

    private func perform(
        _ task: AuthTask,
        _ work: () async throws -> Void,
        onFailure: ((String) -> Void)? = nil
    ) async {
        guard busy == nil, isReady else { return }
        busy = task
        problem = nil
        defer { busy = nil }
        do {
            try await work()
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            return
        } catch let error as ASAuthorizationError where error.code == .canceled {
            return
        } catch is CancellationError {
            return
        } catch let error as ClerkAPIError where error.code == "session_exists" {
            signedInUserChanged()
        } catch {
            let message = AuthCopy.describe(error)
            if let onFailure {
                onFailure(message)
            } else {
                problem = message
            }
        }
    }

    #if DEBUG
    private func applyPreview() {
        guard let preview = LaunchOptions.string("auth").flatMap(AuthStep.init(rawValue:)) else { return }
        step = preview
        if preview == .welcome {
            remembered = RememberedUser(firstName: "Maya", avatarURL: nil, email: "maya@example.com")
        }
        sentTo = RememberedUser.mask("maya@example.com")
        if preview == .code { resendReadyAt = .now.addingTimeInterval(Self.resendCooldown) }
    }
    #endif
}

private extension BGProvider {
    var oauth: OAuthProvider {
        switch self {
        case .google: .google
        case .apple: .apple
        case .facebook: .facebook
        }
    }
}
