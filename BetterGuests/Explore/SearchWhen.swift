import Foundation

enum DateMode: String, CaseIterable {
    case dates, flexible

    var label: String { rawValue.capitalized }
}

enum DateFlex: String, CaseIterable {
    case exact, one, two, three, week

    var label: String {
        switch self {
        case .exact: "Exact dates"
        case .one: "± 1 day"
        case .two: "± 2 days"
        case .three: "± 3 days"
        case .week: "± 7 days"
        }
    }

    var days: Int {
        switch self {
        case .exact: 0
        case .one: 1
        case .two: 2
        case .three: 3
        case .week: 7
        }
    }
}

enum StayLength: String, CaseIterable {
    case weekend, week, month

    var label: String { rawValue.capitalized }
}

struct MonthTile: Equatable, Identifiable {
    let month: Int
    let year: Int

    var id: Int { month }

    var label: String { SearchWhen.calendarSymbols.monthSymbols[month - 1] }

    static func upcoming(from today: CalendarDay = .today) -> [MonthTile] {
        guard let start = Int(today.iso.dropFirst(5).prefix(2)), let year = Int(today.iso.prefix(4)) else { return [] }
        return (0..<12).map { offset in
            let index = start - 1 + offset
            return MonthTile(month: index % 12 + 1, year: year + index / 12)
        }
    }
}

struct SearchWhen: Equatable {
    var mode = DateMode.dates
    var dates = DateSelection()
    var flex = DateFlex.exact
    var length = StayLength.weekend
    var months: [Int] = []

    static let calendarSymbols: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }()

    var chosenDates: DateSelection { mode == .dates ? dates : DateSelection() }

    var text: String {
        if mode == .flexible {
            let names = months.map { Self.calendarSymbols.shortMonthSymbols[$0 - 1] }.joined(separator: ", ")
            let stay = "A \(length.rawValue)"
            return names.isEmpty ? stay : "\(stay) in \(names)"
        }
        guard dates.start != nil else { return "" }
        return flex == .exact ? dates.summary : "\(dates.summary) (± \(flex.days))"
    }

    mutating func toggle(month: Int) {
        if let index = months.firstIndex(of: month) {
            months.remove(at: index)
        } else {
            months.append(month)
        }
    }

    static func fromLaunchOptions() -> SearchWhen {
        var when = SearchWhen(dates: .fromLaunchOptions())
        if LaunchOptions.string("datemode") == DateMode.flexible.rawValue {
            when.mode = .flexible
            when.length = .week
            when.months = [1, 3]
        }
        return when
    }
}
