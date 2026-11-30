import Foundation

struct ProfileStat: Identifiable, Equatable {
    let value: String
    let label: String

    var id: String { label }

    static let unknown = "–"

    static func trips(_ stamps: [TravelStamp]?) -> ProfileStat {
        let count = stamps?.count
        return ProfileStat(value: count.map(String.init) ?? unknown, label: count == 1 ? "Trip" : "Trips")
    }

    static func reviews(_ count: Int?) -> ProfileStat {
        ProfileStat(value: count.map(String.init) ?? unknown, label: count == 1 ? "Review" : "Reviews")
    }

    static func tenure(since iso: String?, now: Date = .now) -> ProfileStat {
        guard let iso, let start = ISO8601DateFormatter().date(from: iso) else {
            return ProfileStat(value: unknown, label: "Years on Better Guests")
        }
        let span = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: start, to: now)
        let years = span.year ?? 0
        if years > 0 {
            return ProfileStat(value: String(years), label: "\(years == 1 ? "Year" : "Years") on Better Guests")
        }
        let months = span.month ?? 0
        if months > 0 {
            return ProfileStat(value: String(months), label: "\(months == 1 ? "Month" : "Months") on Better Guests")
        }
        return ProfileStat(value: "<1", label: "Month on Better Guests")
    }
}

struct TravelStamp: Identifiable, Equatable {
    let id: String
    let city: String
    let region: String
    let when: String

    var place: String {
        [city, region].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    static func earned(from bookings: [Booking], today: String = Dates.today()) -> [TravelStamp] {
        bookings
            .filter { booking in
                guard booking.isGuest else { return false }
                if booking.status == .completed { return true }
                return booking.status == .confirmed && String(booking.endsOn.prefix(10)) < today
            }
            .sorted { $0.endsOn > $1.endsOn }
            .map { booking in
                TravelStamp(
                    id: booking.id,
                    city: booking.listingCity.flatMap { $0.isEmpty ? nil : $0 } ?? booking.listingTitle,
                    region: booking.listingRegion ?? "",
                    when: Dates.monthYear(booking.endsOn)
                )
            }
    }
}
