enum Route: Hashable {
    case listing(Listing)
    case trip(Booking)
    case thread(Conversation)
    case reservation(Booking)
    case hostListings
    case bookingRequests
}
