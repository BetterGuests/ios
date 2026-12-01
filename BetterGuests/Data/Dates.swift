import Foundation

enum Dates {
    private static let locale = Locale(identifier: "en_US")
    private static let utc = TimeZone(identifier: "UTC") ?? .gmt

    static func instant(_ iso: String) -> Date? {
        let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        return (try? fractional.parse(iso)) ?? (try? Date.ISO8601FormatStyle().parse(iso))
    }

    static func calendarDay(_ isoDay: String) -> Date? {
        instant(String(isoDay.prefix(10)) + "T00:00:00Z")
    }

    static func today(_ now: Date = .now) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: now)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func day(_ isoDay: String) -> String {
        guard let date = calendarDay(isoDay) else { return "" }
        return format(date, "EEEMMMd", zone: utc)
    }

    static func shortRange(_ start: String, _ end: String) -> String {
        guard let first = calendarDay(start), let last = calendarDay(end) else { return "" }
        let formatter = DateIntervalFormatter()
        formatter.locale = locale
        formatter.timeZone = utc
        formatter.dateTemplate = "MMMd"
        return formatter.string(from: first, to: last)
    }

    static func moment(_ iso: String, timeZone: String) -> String {
        guard let date = instant(iso) else { return "" }
        return format(date, "EEEMMMdjmmz", zone: TimeZone(identifier: timeZone) ?? .current)
    }

    static func clock(_ iso: String) -> String {
        guard let date = instant(iso) else { return "" }
        return format(date, "jmm", zone: .current)
    }

    static func dayLabel(_ iso: String) -> String {
        guard let date = instant(iso) else { return "" }
        return format(date, "EEEEMMMMd", zone: .current)
    }

    static func sameDay(_ first: String, _ second: String) -> Bool {
        guard let a = instant(first), let b = instant(second) else { return false }
        return Calendar.current.isDate(a, inSameDayAs: b)
    }

    static func shortAge(_ iso: String?, now: Date = .now) -> String {
        guard let iso, let then = instant(iso) else { return "" }
        let age = now.timeIntervalSince(then)
        if age < 60 { return "now" }
        if age < 3600 { return "\(Int(age / 60))m" }
        if age < 86_400 { return "\(Int(age / 3600))h" }
        return format(then, "MMMd", zone: .current)
    }

    static func shortMoment(_ iso: String) -> String {
        guard let date = instant(iso) else { return "" }
        return format(date, "MMMdjmm", zone: .current)
    }

    static func longDay(_ iso: String) -> String {
        guard let date = instant(iso) else { return "" }
        return format(date, "MMMMd", zone: .current)
    }

    static func monthDay(_ iso: String) -> String {
        guard let date = instant(iso) else { return "" }
        return format(date, "MMMd", zone: utc)
    }

    static func monthYear(_ iso: String) -> String {
        guard let date = instant(iso) else { return "" }
        return format(date, "MMMMyyyy", zone: utc)
    }

    private static func format(_ date: Date, _ template: String, zone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = zone
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: date)
    }
}
