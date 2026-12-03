import Foundation

/// A check started on a computer shows a QR code for
/// `https://<site>/verify/continue#t=<token>`. The token sits in the URL fragment so it
/// never reaches servers; this phone reads it and joins the same check.
enum IDHandoff {
    static let path = "/verify/continue"
    private static let pattern = "^[A-Za-z0-9_-]{20,128}$"

    static func token(from url: URL) -> String? {
        guard url.path == path, let fragment = url.fragment else { return nil }
        var components = URLComponents()
        components.query = fragment
        guard let token = components.queryItems?.first(where: { $0.name == "t" })?.value,
              token.range(of: pattern, options: .regularExpression) != nil else { return nil }
        return token
    }
}

struct IDClaim: Identifiable {
    let token: String
    var id: String { token }
}
