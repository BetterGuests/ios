import Foundation
import UIKit

enum FeedbackKind: String, Sendable, CaseIterable, Identifiable {
    case bug, idea

    var id: String { rawValue }

    var label: String {
        switch self {
        case .bug: "Report a bug"
        case .idea: "Share an idea"
        }
    }
}

enum FeedbackStep: String, Sendable, CaseIterable, Identifiable {
    case general
    case booking
    case hostApproval = "host_approval"
    case arrival
    case checkout
    case reviews
    case payout

    var id: String { rawValue }

    var label: String {
        switch self {
        case .general: "Something else"
        case .booking: "Booking a stay"
        case .hostApproval: "Host approval"
        case .arrival: "Arriving"
        case .checkout: "Checking out"
        case .reviews: "Reviews"
        case .payout: "Payouts"
        }
    }
}

enum FeedbackLimits {
    static let maximumMessage = 4000
    static let maximumScreenshotBytes = 2 << 20

    /// The server takes at most 2 MB. Shrinks the longest side, then the quality, until it fits.
    static func screenshotData(from image: UIImage) -> Data? {
        var longest: CGFloat = 1600
        while longest >= 400 {
            let scale = min(1, longest / max(image.size.width, image.size.height))
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let format = UIGraphicsImageRendererFormat.default()
            format.scale = 1
            let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: size))
            }
            for quality in [0.8, 0.6, 0.4] {
                if let data = resized.jpegData(compressionQuality: quality), data.count <= maximumScreenshotBytes {
                    return data
                }
            }
            longest -= 400
        }
        return nil
    }
}

struct FeedbackRequest: Encodable, Equatable, Sendable {
    let kind: String
    let step: String
    let message: String
    let platform = "ios"
    let page: String
    /// Encoded as base64, which is what the server's `[]byte` field reads.
    let screenshot: Data?

    init(kind: FeedbackKind, step: FeedbackStep, message: String, page: String, screenshot: Data?) {
        self.kind = kind.rawValue
        self.step = step.rawValue
        self.message = message.trimmingCharacters(in: .whitespacesAndNewlines)
        self.page = String(page.prefix(300))
        self.screenshot = screenshot
    }
}

extension MemberAPI {
    func sendFeedback(_ request: FeedbackRequest) async throws {
        try requireSignIn()
        if isSample { return }
        try await client.send(.post, "api/v1/feedback", body: request, token: await session.token())
    }
}
