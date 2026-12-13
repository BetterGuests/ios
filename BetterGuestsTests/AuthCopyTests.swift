import AuthenticationServices
import XCTest
@testable import BetterGuests

final class AuthCopyTests: XCTestCase {
    func testAppleFailuresPointToSettingsOrEmail() {
        XCTAssertEqual(AuthCopy.describe(ASAuthorizationError(.failed)), AuthCopy.appleUnavailable)
        XCTAssertEqual(AuthCopy.describe(ASAuthorizationError(.unknown)), AuthCopy.appleUnavailable)
    }

    func testOfflineStillReadsAsAConnectionProblem() {
        XCTAssertEqual(AuthCopy.describe(URLError(.notConnectedToInternet)), "Check your connection and try again.")
    }
}
