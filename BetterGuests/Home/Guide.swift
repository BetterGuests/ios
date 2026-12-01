import Foundation

struct Guide: Identifiable {
    struct Step: Identifiable {
        let id: String
        let art: String
        let title: String
        let body: String
    }

    let id: String
    let title: String
    let steps: [Step]

    static let cashback = Guide(id: "cashback", title: "How cashback works", steps: [
        Step(
            id: "tasks", art: "tasks", title: "Do checkout jobs.",
            body: "Send photos within 24 hours after checkout. Verified ID required."
        ),
        Step(
            id: "review", art: "review", title: "Your host checks the photos.",
            body: "They have 72 hours after checkout to reject one, with a reason. If they say nothing, it counts."
        ),
        Step(
            id: "refund", art: "refund", title: "Get money back.",
            body: "Each photo that counts earns its share of a bundle, usually $50 a bundle, up to 25% of what you paid. With a cleaning fee, photos earn back that fee instead. Paid to your card after review closes."
        ),
    ])

    static let verification = Guide(id: "verification", title: "ID verification", steps: [
        Step(
            id: "scan", art: "scan", title: "Photograph your ID.",
            body: "License, state ID or passport. New Hampshire and Rhode Island residents use a passport."
        ),
        Step(
            id: "review", art: "id", title: "Our team reviews it.",
            body: "Photos are deleted after the decision."
        ),
        Step(
            id: "confirm", art: "confirm", title: "Hosts never see your ID.",
            body: "Hosts see only that it was reviewed. We ask again after a year."
        ),
    ])

    static let disputes = Guide(id: "disputes", title: "How photo review works", steps: [
        Step(
            id: "flag", art: "flag", title: "Your host decides on chore photos.",
            body: "Hosts can reject a photo, with a reason, up to 72 hours after checkout."
        ),
        Step(
            id: "evidence", art: "evidence", title: "A rejection comes with a reason.",
            body: "Your trip shows it. There is no appeal."
        ),
        Step(
            id: "decision", art: "decision", title: "No answer means it counts.",
            body: "Cash back goes to the card you paid with after review closes. Damage is not part of photo review."
        ),
    ])
}
