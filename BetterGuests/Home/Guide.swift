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
}
