import Foundation

/// Pure rules for the ID check, ported from the web app's `identity/flow.ts`,
/// `steps.ts` and `issuers.ts`. The server decides; these only shape the screens.
enum IDFlow {
    enum Opening: Equatable {
        case leave
        case result(IDSession)
        case disclosure
    }

    enum Step: Hashable {
        case kind, issuer, review
        case side(IDSide)
    }

    static let passportOnlyIssuers: Set<String> = ["NH", "RI"]
    static let noBarcodeIssuers: Set<String> = ["NE", "NH", "OR", "RI", "TX", "VA"]
    private static let beingChecked: Set<IDSession.State> = [.processing, .manualReview]

    static func opening(standing: VerificationStanding?, latest: IDSession?, updating: Bool) -> Opening {
        if let standing, standing.verified, standing.status != "needs_review", !updating { return .leave }
        if let latest, beingChecked.contains(latest.state) { return .result(latest) }
        let lapsed = standing?.verified == false
        if let latest, latest.state == .verified, !lapsed, !updating { return .result(latest) }
        return .disclosure
    }

    /// frontOnly: the barcode will not be read, so the back is not needed.
    static func sides(for kind: IDDocumentType, selfieRequired: Bool = false, frontOnly: Bool = false) -> [IDSide] {
        let document: [IDSide] = kind == .passport ? [.passport] : (frontOnly ? [.front] : [.front, .back])
        return selfieRequired ? document + [.selfie] : document
    }

    static func passportOnly(_ issuer: String) -> Bool { passportOnlyIssuers.contains(issuer) }

    static func readsBarcode(issuer: String, skip: Bool) -> Bool {
        !skip && !noBarcodeIssuers.contains(issuer)
    }

    static func readyToSend(_ session: IDSession, frontOnly: Bool = false) -> Bool {
        guard let kind = session.documentType else { return false }
        return sides(for: kind, selfieRequired: session.selfieRequired, frontOnly: frontOnly)
            .allSatisfy { session.sidesUploaded.contains($0) }
    }

    static func steps(askIssuer: Bool, sides: [IDSide]) -> [Step] {
        [.kind] + (askIssuer ? [.issuer] : []) + sides.map(Step.side) + [.review]
    }

    static func nextOpenStep(sides: [IDSide], uploaded: [IDSide]) -> Step {
        sides.first { !uploaded.contains($0) }.map(Step.side) ?? .review
    }

    static func stepBefore(_ steps: [Step], _ step: Step) -> Step? {
        guard let index = steps.firstIndex(of: step), index > 0 else { return nil }
        return steps[index - 1]
    }

    /// Whether the check is still open for photos (not sent, not ended).
    static func isCapturing(_ state: IDSession.State) -> Bool {
        state == .awaitingDocument || state == .documentReceived
    }

    static func tips(for problems: [String], side: IDSide) -> [String] {
        problems.compactMap { problem in
            switch problem {
            case "blurry":
                side == .selfie
                    ? "It looks a little blurry. Hold still and try again."
                    : "It looks a little blurry. Hold still or tap to focus."
            case "glare":
                side == .selfie
                    ? "There’s glare. Turn away from the bright light."
                    : "There’s glare. Tilt the ID away from the light."
            case "too_dark": "It’s a bit dark. Try somewhere brighter."
            default: nil
            }
        }
    }

    static let decisionCopy: [String: String] = [
        "unreadable": "We couldn’t read your ID clearly.",
        "expired": "That ID has expired.",
        "mismatch": "The details on the ID didn’t match each other.",
        "suspected_tampering": "We couldn’t accept that ID.",
        "unsupported_document": "We can’t accept that type of document yet.",
        "review_window_closed": "We didn’t review your photos in time, so we deleted them.",
        "revoked_by_team": "Our team withdrew this check.",
    ]

    static func submitQuery(issuer: String, skipBarcode: Bool) -> [URLQueryItem] {
        var query: [URLQueryItem] = []
        if !issuer.isEmpty { query.append(URLQueryItem(name: "issuing_region", value: issuer)) }
        if skipBarcode { query.append(URLQueryItem(name: "barcode", value: "skip")) }
        return query
    }

    /// The state or province that issued a license or state ID.
    static let issuers: [(code: String, name: String)] = [
        ("AL", "Alabama"), ("AK", "Alaska"), ("AZ", "Arizona"), ("AR", "Arkansas"), ("CA", "California"),
        ("CO", "Colorado"), ("CT", "Connecticut"), ("DE", "Delaware"), ("DC", "District of Columbia"),
        ("FL", "Florida"), ("GA", "Georgia"), ("HI", "Hawaii"), ("ID", "Idaho"), ("IL", "Illinois"),
        ("IN", "Indiana"), ("IA", "Iowa"), ("KS", "Kansas"), ("KY", "Kentucky"), ("LA", "Louisiana"),
        ("ME", "Maine"), ("MD", "Maryland"), ("MA", "Massachusetts"), ("MI", "Michigan"), ("MN", "Minnesota"),
        ("MS", "Mississippi"), ("MO", "Missouri"), ("MT", "Montana"), ("NE", "Nebraska"), ("NV", "Nevada"),
        ("NH", "New Hampshire"), ("NJ", "New Jersey"), ("NM", "New Mexico"), ("NY", "New York"),
        ("NC", "North Carolina"), ("ND", "North Dakota"), ("OH", "Ohio"), ("OK", "Oklahoma"), ("OR", "Oregon"),
        ("PA", "Pennsylvania"), ("RI", "Rhode Island"), ("SC", "South Carolina"), ("SD", "South Dakota"),
        ("TN", "Tennessee"), ("TX", "Texas"), ("UT", "Utah"), ("VT", "Vermont"), ("VA", "Virginia"),
        ("WA", "Washington"), ("WV", "West Virginia"), ("WI", "Wisconsin"), ("WY", "Wyoming"),
        ("PR", "Puerto Rico"), ("GU", "Guam"), ("VI", "U.S. Virgin Islands"), ("AS", "American Samoa"),
        ("MP", "Northern Mariana Islands"), ("AB", "Alberta (Canada)"), ("BC", "British Columbia (Canada)"),
        ("MB", "Manitoba (Canada)"), ("NB", "New Brunswick (Canada)"), ("NL", "Newfoundland and Labrador (Canada)"),
        ("NS", "Nova Scotia (Canada)"), ("ON", "Ontario (Canada)"), ("PE", "Prince Edward Island (Canada)"),
        ("QC", "Quebec (Canada)"), ("SK", "Saskatchewan (Canada)"), ("NT", "Northwest Territories (Canada)"),
        ("NU", "Nunavut (Canada)"), ("YT", "Yukon (Canada)"),
    ]
}
