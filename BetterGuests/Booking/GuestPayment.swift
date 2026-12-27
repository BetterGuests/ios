import BetterGuestsUI
import Foundation
import Observation

enum StripeCheckout {
    static let host = "checkout.stripe.com"
    static let refusedMessage = "This checkout link is not secure, so we did not open it."

    static func url(_ link: String) -> URL? {
        guard let url = CheckoutQuote.secureURL(link),
              url.host()?.lowercased() == host,
              url.user() == nil,
              url.password() == nil,
              url.port == nil else { return nil }
        return url
    }

    static func page(_ link: String) -> CheckoutPage? {
        url(link).map { CheckoutPage(url: $0) }
    }
}

enum PaidPlace {
    static func requestLabel(paysHere: Bool) -> String {
        paysHere ? "Hold my card and request" : "Request"
    }

    static func requestCopy(paysHere: Bool) -> [String] {
        guard paysHere else { return ["Your host confirms your request, then you pay the host directly."] }
        return [
            "Next, Stripe holds your card. You are charged only if the host accepts.",
            "Once your card is held, your host has 12 hours to answer. You are charged only if they accept.",
        ]
    }

    static let appUpdateCode = "app_update_needed"
    static let appUpdateMessage = "This place takes payment here. Check the total, then try again."
    static let priceChangedCode = "price_changed"
    static let priceChangedMessage = "The price changed. Check the new total."

    static func staleQuoteMessage(for error: any Error, paysHere: Bool) -> String? {
        switch (error as? APIError)?.code {
        case appUpdateCode: appUpdateMessage
        case priceChangedCode where paysHere: priceChangedMessage
        default: nil
        }
    }
}

private struct ContinueCheckoutReply: Decodable {
    let checkoutUrl: String
}

extension MemberAPI {
    func continueCheckout(bookingID: String) async throws -> String {
        try requireSignIn()
        let reply: ContinueCheckoutReply = try await client.send(
            .post, "api/v1/bookings/\(bookingID)/checkout", token: await session.token()
        )
        return reply.checkoutUrl
    }
}

@MainActor
@Observable
final class PaidRequestModel {
    var page: CheckoutPage?
    private(set) var booking: Booking?
    private(set) var checkFailed = false
    private(set) var isBusy = false

    let bookingID: String
    @ObservationIgnored let api: MemberAPI

    init(bookingID: String, api: MemberAPI) {
        self.bookingID = bookingID
        self.api = api
    }

    var card: TripCardModel? {
        booking.map { TripCardModel(booking: $0, stay: nil) }
    }

    @discardableResult
    func open(_ link: String) -> Bool {
        page = StripeCheckout.page(link)
        return page != nil
    }

    func check() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        await load()
    }

    func pay() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            let link = try await api.continueCheckout(bookingID: bookingID)
            if !open(link) { BGErrorToast.show(StripeCheckout.refusedMessage) }
        } catch is CancellationError {
        } catch {
            BGErrorToast.show(APIError.reason(for: error))
            await load()
        }
    }

    func withdraw() async {
        guard !isBusy, let current = booking else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            booking = try await api.cancelRequest(current)
        } catch is CancellationError {
        } catch {
            BGErrorToast.show(APIError.reason(for: error))
            await load()
        }
    }

    private func load() async {
        do {
            booking = try await api.booking(id: bookingID)
            checkFailed = false
        } catch is CancellationError {
        } catch {
            booking = nil
            checkFailed = true
        }
    }
}
