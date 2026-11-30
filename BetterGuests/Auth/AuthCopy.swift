import ClerkKit
import Foundation

enum AuthCopy {
    static let invalidEmail = "Enter an email like name@example.com."
    static let slowLoad = "This is taking longer than usual. Check your connection and try again."
    static let missingName = "Add your first and last name so hosts know who is coming."
    static let nameNotSaved = "We could not save your name. Try again."
    static let extraStep = "This account needs one more step that is not ready here yet. Contact support."
    static let signUpIncomplete = "We need one more detail to finish your account. Contact support."
    static let unsupportedIdentifier = "We cannot send a code to that. Try another way in."

    private static let wrongCode = "That code is not right. Check it and try again."
    private static let tooManyTries = "Too many tries. Wait a minute, then try again."
    private static let notAPerson = "We could not confirm you are a person. Try again."
    private static let network = "We could not reach BetterGuests. Check your connection and try again."
    private static let fallback = "Something went wrong on our end. Try again in a moment."

    private static let byCode: [String: String] = [
        "form_code_incorrect": wrongCode,
        "verification_failed": wrongCode,
        "verification_expired": "That code has expired. Send a new one.",
        "too_many_requests": tooManyTries,
        "rate_limit_exceeded": tooManyTries,
        "network_error": network,
        "form_param_format_invalid": "That does not look right. Check it and try again.",
        "form_identifier_exists": "That is already in use. Try signing in again.",
        "captcha_invalid": notAPerson,
        "captcha_failed": notAPerson,
        "captcha_unavailable": notAPerson,
        "identifier_not_supported": unsupportedIdentifier,
        "oauth_failed": "That did not work. Try again, or use your email.",
        "external_account_not_found": "We could not set up an account with that login. Try your email.",
        "external_account_exists": "That login is already linked to an account. Try signing in again.",
    ]

    static func describe(_ error: any Error) -> String {
        if let error = error as? ClerkAPIError { return byCode[error.code] ?? fallback }
        if error is URLError { return network }
        return fallback
    }

    static func normalizedEmail(_ raw: String) -> String? {
        let email = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return email.wholeMatch(of: /[^\s@]+@[^\s@]+\.[^\s@]+/) == nil ? nil : email
    }
}
