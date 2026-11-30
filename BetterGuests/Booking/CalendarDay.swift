import Foundation

struct CalendarDay: Hashable, Comparable, Sendable {
    private let date: Date

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = 1
        return calendar
    }()

    private init(date: Date) {
        self.date = date
    }

    init?(iso: String) {
        guard let date = Dates.calendarDay(iso) else { return nil }
        self.date = date
    }

    static var today: CalendarDay {
        CalendarDay(iso: Dates.today()) ?? CalendarDay(date: .now)
    }

    static func < (first: CalendarDay, second: CalendarDay) -> Bool {
        first.date < second.date
    }

    var iso: String {
        let parts = Self.calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    var number: Int { Self.calendar.component(.day, from: date) }
    var weekdayIndex: Int { Self.calendar.component(.weekday, from: date) - 1 }

    func adding(days: Int) -> CalendarDay {
        CalendarDay(date: Self.calendar.date(byAdding: .day, value: days, to: date) ?? date)
    }

    func adding(months: Int) -> CalendarDay {
        CalendarDay(date: Self.calendar.date(byAdding: .month, value: months, to: date) ?? date)
    }

    func days(until other: CalendarDay) -> Int {
        Self.calendar.dateComponents([.day], from: date, to: other.date).day ?? 0
    }

    var firstOfMonth: CalendarDay { adding(days: 1 - number) }

    var daysInMonth: Int { Self.calendar.range(of: .day, in: .month, for: date)?.count ?? 30 }

    func formatted(_ template: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Self.calendar.locale
        formatter.timeZone = Self.calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: date)
    }
}

struct BookedRange: Decodable, Equatable, Sendable {
    let startsOn: String
    let endsOn: String

    var start: CalendarDay? { CalendarDay(iso: startsOn) }
    var end: CalendarDay? { CalendarDay(iso: endsOn) }

    func covers(night: CalendarDay) -> Bool {
        guard let start, let end else { return false }
        return night >= start && night < end
    }

    func overlaps(from: CalendarDay, to: CalendarDay) -> Bool {
        guard let start, let end else { return false }
        return from < end && to > start
    }
}

struct BookedDates: Decodable {
    let booked: [BookedRange]
}

struct DateSelection: Equatable, Sendable {
    var start: CalendarDay?
    var end: CalendarDay?

    var nights: Int {
        guard let start, let end else { return 0 }
        return start.days(until: end)
    }

    var summary: String {
        guard let start else { return "" }
        guard let end else { return start.formatted("MMMd") }
        return "\(start.formatted("MMMd")) – \(end.formatted("MMMd"))"
    }

    static func fromLaunchOptions() -> DateSelection {
        let days = (LaunchOptions.string("dates") ?? "").split(separator: ",").map { CalendarDay(iso: String($0)) }
        guard days.count == 2 else { return DateSelection() }
        return DateSelection(start: days[0], end: days[1])
    }

    private func completesStay(_ day: CalendarDay, booked: [BookedRange]) -> Bool {
        guard let start, end == nil, day > start else { return false }
        return !booked.contains { $0.overlaps(from: start, to: day) }
    }

    func isUnavailable(_ day: CalendarDay, booked: [BookedRange]) -> Bool {
        booked.contains { $0.covers(night: day) } && !completesStay(day, booked: booked)
    }

    func picking(_ day: CalendarDay, booked: [BookedRange]) -> DateSelection {
        if completesStay(day, booked: booked) { return DateSelection(start: start, end: day) }
        if booked.contains(where: { $0.covers(night: day) }) { return self }
        return DateSelection(start: day, end: nil)
    }
}

struct CancellationNote {
    let lead: String
    let strong: String

    private static let fullRefundNoticeDays = 5

    init(checkIn: CalendarDay, today: CalendarDay = .today) {
        let deadline = checkIn.adding(days: -Self.fullRefundNoticeDays)
        if deadline <= today {
            lead = "Free cancellation for"
            strong = "4 hours after approval"
        } else {
            lead = "Free cancellation until"
            strong = deadline.formatted("MMMMd")
        }
    }
}
