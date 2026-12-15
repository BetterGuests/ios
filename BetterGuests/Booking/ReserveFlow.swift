import Foundation

enum BookingMode: Equatable, Sendable {
    case deciding, request, reserve
}

struct ReserveFlow: Equatable, Sendable {
    private(set) var mode: BookingMode = .deciding
    private(set) var closedCheckout: CheckoutQuoteRequest?
    private var isRefused = false

    mutating func settle(with quote: Quote?) {
        guard !isRefused else { return }
        if let quote {
            mode = quote.isDirectCheckout ? .reserve : .request
        } else if mode == .deciding {
            mode = .request
        }
    }

    mutating func fallBackToRequest() {
        isRefused = true
        mode = .request
        closedCheckout = nil
    }

    mutating func checkoutClosed(for request: CheckoutQuoteRequest?) {
        closedCheckout = request
    }

    mutating func stayChanged(to request: CheckoutQuoteRequest?) {
        if closedCheckout != request { closedCheckout = nil }
    }

    func hasClosedCheckout(for request: CheckoutQuoteRequest?) -> Bool {
        request != nil && closedCheckout == request
    }
}
