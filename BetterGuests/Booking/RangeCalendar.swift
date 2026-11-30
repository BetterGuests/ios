import BetterGuestsUI
import SwiftUI

struct RangeCalendar: View {
    @Binding var selection: DateSelection
    var booked: [BookedRange] = []
    var minimumNights = 1

    private static let monthCount = 12
    private static let weekdays = ["S", "M", "T", "W", "T", "F", "S"]
    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
    private static let cellHeight: CGFloat = 46

    private let today = CalendarDay.today

    var body: some View {
        VStack(spacing: 8) {
            weekdayRow
            ScrollView {
                LazyVStack(alignment: .leading, spacing: BGSpace.card) {
                    ForEach(0..<Self.monthCount, id: \.self) { offset in
                        month(today.firstOfMonth.adding(months: offset))
                    }
                }
                .padding(.bottom, BGSpace.control)
            }
            .scrollIndicators(.hidden)
        }
    }

    private var weekdayRow: some View {
        HStack(spacing: 0) {
            ForEach(Array(Self.weekdays.enumerated()), id: \.offset) { _, name in
                Text(name)
                    .font(BGFont.sans(12, weight: .medium))
                    .foregroundStyle(BGColor.ink3)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private func month(_ first: CalendarDay) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(first.formatted("MMMMyyyy"))
                .font(BGFont.sans(16, weight: .medium))
                .foregroundStyle(BGColor.ink)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Self.columns, spacing: 4) {
                ForEach(0..<first.weekdayIndex, id: \.self) { blank in
                    Color.clear.frame(height: Self.cellHeight).id("blank-\(first.iso)-\(blank)")
                }
                ForEach(0..<first.daysInMonth, id: \.self) { index in
                    cell(first.adding(days: index))
                }
            }
        }
    }

    private func cell(_ day: CalendarDay) -> some View {
        let isStart = selection.start == day
        let isEnd = selection.end == day
        let isEdge = isStart || isEnd
        let isBetween = selection.start.map { day > $0 } == true && selection.end.map { day < $0 } == true
        let isDisabled = day < today || (!isEdge && selection.isUnavailable(day, booked: booked)) || isTooShort(day)
        return Button {
            selection = selection.picking(day, booked: booked)
        } label: {
            Text("\(day.number)")
                .font(BGFont.sans(15, weight: isEdge ? .semibold : .regular))
                .monospacedDigit()
                .strikethrough(isDisabled && day >= today)
                .foregroundStyle(isEdge ? BGColor.onPrimary : isDisabled ? BGColor.ink3.opacity(0.55) : BGColor.ink)
                .frame(width: Self.cellHeight, height: Self.cellHeight)
                .background {
                    if isEdge { Circle().fill(BGColor.primary) }
                }
                .frame(maxWidth: .infinity)
                .background {
                    if selection.end != nil && (isBetween || isEdge) {
                        HStack(spacing: 0) {
                            (isStart ? Color.clear : BGColor.sunken)
                            (isEnd ? Color.clear : BGColor.sunken)
                        }
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .accessibilityLabel(Text(day.formatted("EEEEMMMMd") + (isDisabled ? ", unavailable" : "")))
        .accessibilityAddTraits(isEdge || isBetween ? .isSelected : [])
    }

    private func isTooShort(_ day: CalendarDay) -> Bool {
        guard let start = selection.start, selection.end == nil, day > start else { return false }
        return start.days(until: day) < minimumNights
    }
}
