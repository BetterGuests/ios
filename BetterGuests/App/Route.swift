enum Route: Hashable {
    case listing(Listing)
    case trip(Booking)
    case checkout(Booking, CheckoutEntry)
    case review(String)
    case thread(Conversation)
    case hosting
    case hostListings
    case hostDiscounts
    case bookingRequests
    case map(String)
    case wishlist(String)
}
