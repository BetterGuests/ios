import UIKit
import XCTest
@testable import BetterGuests

@MainActor
final class ChatPhotoTests: XCTestCase {
    private let conversation = Conversation(
        id: "c1", listingId: "l1", listingTitle: "Quiet Loft", role: "guest", counterpartyName: "Jordan"
    )

    private func bodyObject(_ seen: StubServer.Seen) -> [String: Any]? {
        try? JSONSerialization.jsonObject(with: seen.body) as? [String: Any]
    }

    private func picture(width: CGFloat, height: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    func testUploadAsksForATicketThenPutsTheBytes() async throws {
        let client = StubServer.client(.init(status: 201, body: #"{"upload_url":"http://server.test/bucket/photo","image_key":"chat/c1/u1/p.upload"}"#))
        let api = MemberAPI(client: client, session: TokenSession())
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0x00])
        let key = try await api.uploadChatPhoto(jpeg, conversationID: "c1")
        XCTAssertEqual(key, "chat/c1/u1/p.upload")
        XCTAssertEqual(StubServer.seen.count, 2)
        let ticket = StubServer.seen[0]
        XCTAssertEqual(ticket.method, "POST")
        XCTAssertEqual(ticket.url.path, "/api/v1/conversations/c1/images")
        XCTAssertEqual(bodyObject(ticket)?["content_type"] as? String, "image/jpeg")
        XCTAssertEqual(bodyObject(ticket)?["size_bytes"] as? Int, 4)
        let put = StubServer.seen[1]
        XCTAssertEqual(put.method, "PUT")
        XCTAssertEqual(put.url.path, "/bucket/photo")
        XCTAssertEqual(put.headers["Content-Type"], "image/jpeg")
        XCTAssertNil(put.headers["Authorization"])
    }

    func testPhotosSwitchedOffShowTheServerReason() async {
        let client = StubServer.client(.init(status: 422, body: #"{"error":"Photos are not available right now."}"#))
        let api = MemberAPI(client: client, session: TokenSession())
        do {
            _ = try await api.uploadChatPhoto(Data([1]), conversationID: "c1")
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(APIError.reason(for: error), "Photos are not available right now.")
            XCTAssertTrue(ThreadLog.isRefusedContent(error))
        }
    }

    func testPhotoMessagesSendTheImageKeyWithAnEmptyBody() throws {
        let outgoing = OutgoingMessage(id: "m1", body: "", replyToId: nil, imageKey: "chat/c1/u1/p.upload")
        let json = try JSONSerialization.jsonObject(with: JSONEncoder.betterGuests.encode(outgoing)) as? [String: String]
        XCTAssertEqual(json, ["id": "m1", "body": "", "image_key": "chat/c1/u1/p.upload"])
    }

    func testMessagesReadTheSignedImageURL() throws {
        let body = #"{"id":"m1","sender_role":"host","body":"","created_at":"2026-11-30T10:00:00Z","image_url":"https://files.test/p.jpg?sig=1"}"#
        let message = try JSONDecoder.betterGuests.decode(ChatMessage.self, from: Data(body.utf8))
        XCTAssertEqual(message.photoURL?.host(), "files.test")
        XCTAssertTrue(message.hasPhoto)
        XCTAssertFalse(message.asRemovalNote.hasPhoto)
        let plain = ChatMessage(id: "m2", senderRole: "host", body: "Hi", createdAt: "2026-11-30T10:00:00Z", imageUrl: "")
        XCTAssertFalse(plain.hasPhoto)
    }

    func testLargePhotosShrinkToTheLongestEdge() throws {
        let jpeg = try XCTUnwrap(ChatPhoto.jpeg(from: picture(width: 4000, height: 1000)))
        XCTAssertLessThanOrEqual(jpeg.count, ChatPhoto.maximumBytes)
        let decoded = try XCTUnwrap(UIImage(data: jpeg))
        XCTAssertEqual(decoded.size.width * decoded.scale, 2048)
        XCTAssertEqual(decoded.size.height * decoded.scale, 512)
    }

    func testSmallPhotosKeepTheirSize() throws {
        let jpeg = try XCTUnwrap(ChatPhoto.jpeg(from: picture(width: 640, height: 480)))
        let decoded = try XCTUnwrap(UIImage(data: jpeg))
        XCTAssertEqual(decoded.size.width * decoded.scale, 640)
    }

    func testSendingAPhotoUploadsThenPostsTheKey() async throws {
        let reply = #"{"upload_url":"http://server.test/bucket/photo","image_key":"k1","messages":[],"has_more":false,"id":"x","sender_role":"guest","body":"","created_at":"2026-11-30T10:00:00Z"}"#
        let client = StubServer.client(.init(status: 201, body: reply))
        let model = ThreadModel(conversation: conversation, api: MemberAPI(client: client, session: TokenSession()), wait: { _ in })
        await model.load()
        StubServer.seen = []
        let task = try XCTUnwrap(model.sendPhoto(Data([0xFF, 0xD8])))
        XCTAssertEqual(model.messages.last?.delivery, .sending)
        XCTAssertNotNil(model.messages.last?.localPhoto)
        await task.value
        XCTAssertEqual(StubServer.seen.map(\.method), ["POST", "PUT", "POST"])
        let send = StubServer.seen[2]
        XCTAssertEqual(send.url.path, "/api/v1/conversations/c1/messages")
        XCTAssertEqual(bodyObject(send)?["image_key"] as? String, "k1")
        XCTAssertEqual(bodyObject(send)?["body"] as? String, "")
    }
}
