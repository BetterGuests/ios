#if DEBUG
import Foundation

private struct SampleRates: Decodable {
    let nightlyCents: [String: Int]
    let arrivalMinimumNights: [String: Int]
    let guestTier: String?
    let discountPercent: Int?
}

extension APIClient {
    func sampleQuote(listingID: String, dates: StayDates) async throws -> Quote {
        let behavior = LaunchOptions.string("quote")
        if behavior == "slow" { try await Task.sleep(for: .seconds(600)) }
        if behavior == "fail" { throw APIError(APIFailure(status: 500)) }
        let listing = try await listing(id: listingID)
        let rates = try await get("", fixture: "fixture-quote-rates", as: [String: SampleRates].self)[listingID]
        guard let price = listing.price,
              let start = CalendarDay(iso: dates.startsOn),
              let end = CalendarDay(iso: dates.endsOn),
              start < end else { throw APIError.notFound }
        let overrides = Dictionary(
            uniqueKeysWithValues: (rates?.nightlyCents ?? [:]).compactMap { day, cents in
                CalendarDay(iso: day).map { ($0, cents) }
            }
        )
        let nights = (0..<start.days(until: end)).map { offset in
            let day = start.adding(days: offset)
            return Quote.Night(date: day.iso, priceCents: overrides[day] ?? price.nightlyCents)
        }
        let stayCents = nights.reduce(0) { $0 + $1.priceCents }
        let arrivalMinimum = rates?.arrivalMinimumNights.first { CalendarDay(iso: $0.key) == start }?.value
        let percent = LaunchOptions.flag("signedin") ? rates?.discountPercent ?? 0 : 0
        let discountCents = stayCents * percent / 100
        let paidStayCents = stayCents - discountCents
        return Quote(
            nights: nights,
            stayCents: paidStayCents,
            totalCents: paidStayCents,
            minimumNights: arrivalMinimum ?? max(listing.minimumNights ?? 1, 1),
            currency: "USD",
            stayBeforeDiscountCents: stayCents,
            guestTier: percent > 0 ? rates?.guestTier : "",
            discountPercent: percent,
            discountCents: discountCents,
            directCheckout: LaunchOptions.flag("directcheckout") ? true : nil
        )
    }

    func sampleCheckoutQuote(listingID: String, request: CheckoutQuoteRequest) async throws -> CheckoutQuote {
        switch LaunchOptions.string("checkoutquote") {
        case "slow": try await Task.sleep(for: .seconds(600))
        case "fail": throw APIError(APIFailure(status: 500))
        case "taken": throw APIError(APIFailure(status: 409))
        case "closed": throw APIError(APIFailure(status: 422))
        case "limited": throw APIError(APIFailure(status: 429, body: Data(#"{"error":"too many price checks, wait a minute"}"#.utf8)))
        case "steps" where request.isReserving:
            let body = #"{"code":"steps_required","error":"finish verifying your account before booking: phone, agreement","missing":["phone","agreement"]}"#
            throw APIError(APIFailure(status: 403, body: Data(body.utf8)))
        default: break
        }
        let quote = try await sampleQuote(listingID: listingID, dates: request.dates)
        let stayCents = quote.listedStayCents
        var lines = [
            CheckoutQuote.Line(kind: .stay, label: StayLine.count(quote.nights.count), amountCents: stayCents),
            CheckoutQuote.Line(kind: .fee, label: "Cleaning fee", amountCents: 9000),
        ]
        if request.pets > 0 {
            lines.append(CheckoutQuote.Line(kind: .fee, label: "Pet fee", amountCents: 5000))
        }
        if quote.nights.count >= 4 {
            lines.append(CheckoutQuote.Line(kind: .discount, label: "Multi-night discount", amountCents: -(stayCents * 5 / 100)))
        }
        let taxableCents = lines.reduce(0) { $0 + $1.signedCents }
        lines.append(CheckoutQuote.Line(kind: .tax, label: "Lodging taxes", amountCents: taxableCents * 12 / 100))
        return CheckoutQuote(
            quoteId: UUID().uuidString.lowercased(),
            bookingUrl: "https://example.com/",
            currency: "USD",
            lines: lines,
            totalCents: lines.reduce(0) { $0 + $1.signedCents }
        )
    }
}
#endif
