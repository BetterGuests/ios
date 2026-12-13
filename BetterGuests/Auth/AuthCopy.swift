import AuthenticationServices
import ClerkKit
import Foundation

enum AuthCopy {
    static let invalidEmail = "Enter an email like name@example.com."
    static let slowLoad = "Still loading. Check your connection."
    static let missingName = "Add your first and last name."
    static let nameNotSaved = "Name not saved. Try again."
    static let extraStep = "This account needs a step the app does not support yet. Contact support."
    static let signUpIncomplete = "Account setup is incomplete. Contact support."
    static let unsupportedIdentifier = "Cannot send a code to that. Try another sign-in method."

    private static let wrongCode = "Wrong code. Try again."
    private static let tooManyTries = "Too many tries. Wait a minute, then try again."
    private static let notAPerson = "Human check failed. Try again."
    private static let network = "Check your connection and try again."
    private static let fallback = "Something went wrong. Try again."
    static let appleUnavailable = "Apple sign-in did not finish. Check you are signed in to your Apple Account in Settings, or use your email."

    private static let byCode: [String: String] = [
        "form_code_incorrect": wrongCode,
        "verification_failed": wrongCode,
        "verification_expired": "Code expired. Send a new one.",
        "too_many_requests": tooManyTries,
        "rate_limit_exceeded": tooManyTries,
        "network_error": network,
        "form_param_format_invalid": "Check it and try again.",
        "form_identifier_exists": "Already in use. Try signing in.",
        "captcha_invalid": notAPerson,
        "captcha_failed": notAPerson,
        "captcha_unavailable": notAPerson,
        "identifier_not_supported": unsupportedIdentifier,
        "oauth_failed": "Sign-in failed. Try again or use your email.",
        "external_account_not_found": "No account for that login. Try your email.",
        "external_account_exists": "Login already linked. Try signing in.",
    ]

    static func describe(_ error: any Error) -> String {
        if let error = error as? ClerkAPIError { return byCode[error.code] ?? fallback }
        if error is URLError { return network }
        if error is ASAuthorizationError { return appleUnavailable }
        return fallback
    }

    static func normalizedEmail(_ raw: String) -> String? {
        let email = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return email.wholeMatch(of: /[^\s@]+@[^\s@]+\.[^\s@]+/) == nil ? nil : email
    }
}
