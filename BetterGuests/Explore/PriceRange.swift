import BetterGuestsUI
import SwiftUI

struct PriceRange: View {
    @Binding var filters: StayFilters
    let listings: [Listing]

    private static let thumb: CGFloat = 28
    private static let chartHeight: CGFloat = 72
    private static let binCount = StayFilters.priceLimit / StayFilters.priceStep

    @State private var dragOrigin: Int?
    let focus: FocusState<PriceBound?>.Binding

    var body: some View {
        VStack(spacing: BGSpace.control) {
            VStack(spacing: 0) {
                histogram
                    .padding(.horizontal, Self.thumb / 2)
                    .padding(.bottom, -Self.thumb / 2)
                track
            }
            HStack(alignment: .bottom, spacing: BGSpace.control) {
                PriceField(bound: .minimum, value: filters.minimumNightly, alignment: .leading, focus: focus) {
                    filters.setMinimumNightly($0)
                }
                Spacer(minLength: 0)
                PriceField(bound: .maximum, value: filters.maximumNightly, alignment: .trailing, focus: focus) {
                    filters.setMaximumNightly($0)
                }
            }
        }
    }

    private var counts: [Int] {
        var counts = Array(repeating: 0, count: Self.binCount)
        for listing in listings {
            counts[min(Self.binCount - 1, listing.wholeDollarNightly / StayFilters.priceStep)] += 1
        }
        return counts
    }

    private var histogram: some View {
        let counts = counts
        let peak = max(1, counts.max() ?? 1)
        return HStack(alignment: .bottom, spacing: 3) {
            ForEach(counts.indices, id: \.self) { index in
                let lower = index * StayFilters.priceStep
                let share = counts[index] == 0 ? 0.04 : max(0.12, Double(counts[index]) / Double(peak))
                UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3)
                    .fill(filters.includesPrice(from: lower, to: lower + StayFilters.priceStep) ? BGColor.accent : BGColor.clear)
                    .frame(height: Self.chartHeight * share)
            }
        }
        .frame(height: Self.chartHeight, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private var track: some View {
        GeometryReader { proxy in
            let travel = max(1, proxy.size.width - Self.thumb)
            let start = travel * CGFloat(filters.minimumNightly) / CGFloat(StayFilters.priceLimit)
            let end = travel * CGFloat(filters.maximumNightly) / CGFloat(StayFilters.priceLimit)
            ZStack(alignment: .leading) {
                Capsule().fill(BGColor.clear).frame(height: 2).padding(.horizontal, Self.thumb / 2)
                Capsule().fill(BGColor.accent)
                    .frame(width: end - start, height: 2)
                    .offset(x: start + Self.thumb / 2)
                handle("Minimum nightly price", at: start, travel: travel, value: filters.minimumNightly) {
                    filters.setMinimumNightly($0)
                }
                handle("Maximum nightly price", at: end, travel: travel, value: filters.maximumNightly) {
                    filters.setMaximumNightly($0)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: Self.thumb)
    }

    private func handle(
        _ label: String,
        at offset: CGFloat,
        travel: CGFloat,
        value: Int,
        set: @escaping (Int) -> Void
    ) -> some View {
        Circle()
            .fill(BGColor.card)
            .overlay(Circle().strokeBorder(BGColor.secondaryBorderHover, lineWidth: 1))
            .shadow(color: .black.opacity(0.14), radius: 6, y: 3)
            .frame(width: Self.thumb, height: Self.thumb)
            .contentShape(Circle().inset(by: -8))
            .offset(x: offset)
            .sidewaysDrag(
                onMove: { across in
                    let origin = dragOrigin ?? value
                    dragOrigin = origin
                    set(StayFilters.price(from: origin, dragged: Double(across / travel)))
                },
                onEnd: { _ in dragOrigin = nil }
            )
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue("\(value) dollars")
            .accessibilityAdjustableAction { direction in
                set(value + (direction == .increment ? StayFilters.priceStep : -StayFilters.priceStep))
            }
    }
}

enum PriceBound: Hashable {
    case minimum, maximum

    var title: String { self == .minimum ? "Minimum" : "Maximum" }
}

private struct PriceField: View {
    let bound: PriceBound
    let value: Int
    let alignment: HorizontalAlignment
    let focus: FocusState<PriceBound?>.Binding
    let commit: (Int) -> Void

    @State private var text = ""

    private var title: String { bound.title }
    private var isFocused: Bool { focus.wrappedValue == bound }

    var body: some View {
        VStack(alignment: alignment, spacing: 8) {
            Text(title)
                .font(BGFont.sans(15, weight: .medium))
                .foregroundStyle(BGColor.ink2)
            HStack(spacing: 4) {
                Text("$").accessibilityHidden(true)
                TextField(title, text: $text)
                    .keyboardType(.numberPad)
                    .focused(focus, equals: bound)
            }
            .font(BGFont.sans(16))
            .monospacedDigit()
            .padding(.horizontal, 20)
            .frame(height: 56)
            .frame(maxWidth: 160)
            .overlay(Capsule().strokeBorder(isFocused ? BGColor.focus : BGColor.secondaryBorder, lineWidth: isFocused ? 2 : 1))
            .contentShape(Capsule())
            .onTapGesture { focus.wrappedValue = bound }
        }
        .onChange(of: value, initial: true) {
            if !isFocused { text = String(value) }
        }
        .onChange(of: isFocused) {
            if !isFocused { text = String(value) }
        }
        .onChange(of: text) {
            if isFocused, let typed = Int(text) { commit(typed) }
        }
    }
}
