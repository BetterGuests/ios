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
            cleaningFeeCents: listing.cleaningFeeCents,
            totalCents: paidStayCents + listing.cleaningFeeCents,
            minimumNights: arrivalMinimum ?? max(listing.minimumNights ?? 1, 1),
            currency: "USD",
            stayBeforeDiscountCents: stayCents,
            guestTier: percent > 0 ? rates?.guestTier : "",
            discountPercent: percent,
            discountCents: discountCents
        )
    }
}
#endif
