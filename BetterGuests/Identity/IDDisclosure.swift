import Foundation

/// The consent text shown before an ID check. Must match the policy version the
/// server accepts (`native-id-2026-11-29`); mirrors the web app's `disclosure.ts`.
enum IDDisclosure {
    struct Item: Equatable {
        let heading: String
        let body: String
    }

    static let documentVersion = "native-id-2026-11-29"

    static let consentLabel = "I agree to BetterGuest collecting and reviewing photos of my ID as described above."

    /// nil for a policy version this build does not know: the person must update the app.
    static func items(for policyVersion: String) -> [Item]? {
        policyVersion == documentVersion ? documentItems : nil
    }

    static let documentItems: [Item] = [
        Item(
            heading: "Why we ask",
            body: "BetterGuest asks guests and hosts to show a government ID before booking or hosting, so everyone knows a real person is on the other side."
        ),
        Item(
            heading: "What we collect",
            body: "Photos of your driver’s license or state ID (front and back), or your passport photo page. The back of a license is needed for its barcode."
        ),
        Item(
            heading: "How it’s checked",
            body: "Our own server reads the barcode or the passport’s machine-readable lines, then a BetterGuest team member looks at the photos. You can choose not to have your barcode read; we then review the front of your ID instead, and that never stops you from booking. Some states’ IDs are never read (Nebraska, Oregon, Texas, Virginia), and New Hampshire and Rhode Island residents use a passport. We don’t scan or measure your face, we don’t ask for a selfie, and we don’t send your ID to any other company or to AI services."
        ),
        Item(
            heading: "What we keep",
            body: "The result and the document type. For a passport, also the issuing country and the month it expires. We don’t keep your name, document number, birth date or anything read from a license barcode."
        ),
        Item(
            heading: "When photos are deleted",
            body: "Within minutes of a decision, or if you cancel or the check expires. If no one has reviewed them within 7 days, they’re deleted and you can try again."
        ),
        Item(
            heading: "What it means",
            body: "A passed check means our team reviewed a government ID for this account. It isn’t a background check, and it doesn’t guarantee anyone’s behavior."
        ),
        Item(
            heading: "Your choices",
            body: "You can cancel before sending, ask us a question, or try again if your check isn’t accepted. If you can’t use a camera, you can choose photos you already have."
        ),
    ]
}
