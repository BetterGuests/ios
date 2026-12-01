import Foundation

enum Route: Hashable {
    case listing(Listing)
    case trip(Booking)
    case checkout(Booking, CheckoutEntry)
    case review(String)
    case thread(Conversation)
    case hostListings
    case bookingRequests
    case map(String)
    case person(Person)
}

struct Person: Hashable {
    let id: String
    let name: String
    let avatarURL: URL?
    var reportConversationID: String?
    var reportTarget: String?
}
