import UIKit

enum ChatPhoto {
    static let contentType = "image/jpeg"
    static let maximumBytes = 7 * 1024 * 1024
    static let longestEdge: CGFloat = 2048

    static func jpeg(from image: UIImage) -> Data? {
        let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        var longest = min(longestEdge, max(pixels.width, pixels.height, 1))
        while longest >= 512 {
            let factor = longest / max(pixels.width, pixels.height, 1)
            let size = CGSize(width: (pixels.width * factor).rounded(), height: (pixels.height * factor).rounded())
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let renderer = UIGraphicsImageRenderer(size: size, format: format)
            for quality in [0.85, 0.7, 0.55] {
                let data = renderer.jpegData(withCompressionQuality: quality) { _ in
                    image.draw(in: CGRect(origin: .zero, size: size))
                }
                if data.count <= maximumBytes { return data }
            }
            longest -= 512
        }
        return nil
    }
}

struct ChatPhotoTicketRequest: Encodable, Equatable {
    let contentType: String
    let sizeBytes: Int
}

private struct ChatPhotoTicket: Decodable {
    let uploadUrl: String
    let imageKey: String
}

extension MemberAPI {
    func uploadChatPhoto(_ jpeg: Data, conversationID: String) async throws -> String {
        try requireSignIn()
        if isSample { return "sample-photo" }
        let ticket: ChatPhotoTicket = try await client.send(
            .post,
            "api/v1/conversations/\(conversationID)/images",
            body: ChatPhotoTicketRequest(contentType: ChatPhoto.contentType, sizeBytes: jpeg.count),
            token: await session.token()
        )
        guard let url = URL(string: ticket.uploadUrl), !ticket.imageKey.isEmpty else { throw APIError.unreadableResponse }
        try await client.upload(jpeg, to: url, contentType: ChatPhoto.contentType)
        return ticket.imageKey
    }
}
