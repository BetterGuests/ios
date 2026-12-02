enum Route: Hashable {
    case listing(Listing)
    case trip(Booking)
    case checkout(Booking, CheckoutEntry)
    case review(String)
    case thread(Conversation)
    case hostListings
    case bookingRequests
    case map(String)
    case wishlists
    case wishlist(String)
}
