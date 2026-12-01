import Foundation

enum IDDocumentType: String, CaseIterable, Identifiable, Sendable {
    case driversLicense = "drivers_license"
    case stateID = "state_id"
    case passport

    var id: String { rawValue }

    var label: String {
        switch self {
        case .driversLicense: "Driver’s license"
        case .stateID: "State ID"
        case .passport: "Passport"
        }
    }

    /// Licenses and state IDs carry a barcode and an issuing state; passports do not.
    var needsIssuer: Bool { self != .passport }
}

enum IDSide: String, Sendable {
    case front, back, passport, selfie

    var name: String {
        switch self {
        case .front: "Front"
        case .back: "Back"
        case .passport: "Photo page"
        case .selfie: "Selfie"
        }
    }

    var title: String {
        switch self {
        case .front: "Front of your ID"
        case .back: "Back of your ID"
        case .passport: "Passport photo page"
        case .selfie: "Take a selfie"
        }
    }

    var hint: String {
        switch self {
        case .front: "Fit the whole card inside the frame."
        case .back: "Make sure the barcode is sharp and not shiny."
        case .passport: "Include the two lines of letters and arrows at the bottom."
        case .selfie: "Look at the camera with your whole face inside the outline."
        }
    }
}

struct IDSession: Decodable, Equatable, Sendable {
    enum State: String, Sendable {
        case notStarted = "not_started"
        case awaitingDocument = "awaiting_document"
        case documentReceived = "document_received"
        case processing
        case manualReview = "manual_review"
        case verified
        case rejected
        case expired
        case cancelled
        case revoked
    }

    let id: String
    let state: State
    let documentType: IDDocumentType?
    let expiresAt: String
    let decisionReason: String
    let sidesUploaded: [IDSide]
    let phoneConnected: Bool
    let selfieRequired: Bool

    init(
        id: String = "",
        state: State,
        documentType: IDDocumentType? = nil,
        expiresAt: String = "",
        decisionReason: String = "",
        sidesUploaded: [IDSide] = [],
        phoneConnected: Bool = false,
        selfieRequired: Bool = false
    ) {
        self.id = id
        self.state = state
        self.documentType = documentType
        self.expiresAt = expiresAt
        self.decisionReason = decisionReason
        self.sidesUploaded = sidesUploaded
        self.phoneConnected = phoneConnected
        self.selfieRequired = selfieRequired
    }

    private enum CodingKeys: String, CodingKey {
        case id, state, documentType, expiresAt, decisionReason, sidesUploaded, phoneConnected, selfieRequired
    }

    /// Reads leniently, like the web app: an unknown state counts as a check that has ended.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(String.self, forKey: .id) ?? ""
        let raw = try values.decodeIfPresent(String.self, forKey: .state) ?? State.notStarted.rawValue
        state = State(rawValue: raw) ?? .expired
        documentType = (try values.decodeIfPresent(String.self, forKey: .documentType)).flatMap(IDDocumentType.init(rawValue:))
        expiresAt = try values.decodeIfPresent(String.self, forKey: .expiresAt) ?? ""
        decisionReason = try values.decodeIfPresent(String.self, forKey: .decisionReason) ?? ""
        sidesUploaded = (try values.decodeIfPresent([String].self, forKey: .sidesUploaded) ?? []).compactMap(IDSide.init(rawValue:))
        phoneConnected = try values.decodeIfPresent(Bool.self, forKey: .phoneConnected) ?? false
        selfieRequired = try values.decodeIfPresent(Bool.self, forKey: .selfieRequired) ?? false
    }
}

struct IDStarted: Decodable, Sendable {
    let session: IDSession
    let handoffToken: String?
    let handoffExpiresAt: String?
}

struct IDUpload: Decodable, Sendable {
    struct Quality: Decodable, Sendable {
        let problems: [String]

        private enum CodingKeys: String, CodingKey {
            case problems = "Problems"
        }

        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            problems = try values.decodeIfPresent([String].self, forKey: .problems) ?? []
        }
    }

    let session: IDSession
    let quality: Quality?
}

struct IDRequirements: Decodable, Equatable, Sendable {
    let policyVersion: String
    let selfiePolicyVersion: String?
    let askState: Bool?

    static let documentOnly = IDRequirements(policyVersion: IDDisclosure.documentVersion, selfiePolicyVersion: nil, askState: false)
}

/// `GET /api/v1/verification/status`: whether the account counts as verified.
struct VerificationStanding: Decodable, Equatable, Sendable {
    let status: String
    let verified: Bool
}
