import BetterGuestsUI
import SwiftUI

struct FiltersSheet: View {
    @Bindable var model: ExploreModel
    @Environment(\.dismiss) private var dismiss

    @State private var titleScrolledAway = false
    @FocusState private var priceFocus: PriceBound?

    private static let gutter: CGFloat = 20
    private static let scrollSpace = "filtersScroll"

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    largeTitle
                    group("Stay options", divided: false) { options }
                    group("Type of place") { categories }
                    group("Price per night") {
                        PriceRange(filters: $model.filters, listings: model.listings, focus: $priceFocus)
                    }
                    group("Guests") { guests }
                }
                .padding(.horizontal, Self.gutter)
            }
            .coordinateSpace(name: Self.scrollSpace)
            .scrollDismissesKeyboard(.interactively)
            footer
        }
        .foregroundStyle(BGColor.ink)
        .presentationBackground(BGColor.card)
        .presentationCornerRadius(BGRadius.sheet)
        .presentationDragIndicator(.visible)
    }

    private var header: some View {
        ZStack {
            Text("Filters")
                .font(BGFont.sans(16, weight: .semibold))
                .opacity(titleScrolledAway ? 1 : 0)
                .offset(y: titleScrolledAway ? 0 : 6)
                .animation(BGMotion.hover, value: titleScrolledAway)
                .accessibilityHidden(true)
            HStack {
                Spacer()
                BGCloseButton("Close filters", tone: .bare) { dismiss() }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .overlay(alignment: .bottom) {
            BGColor.hairline.frame(height: 1).opacity(titleScrolledAway ? 1 : 0)
        }
    }

    private var largeTitle: some View {
        Text("Filters")
            .font(BGFont.sans(28, weight: .semibold))
            .tracking(-1)
            .accessibilityAddTraits(.isHeader)
            .onGeometryChange(for: Bool.self) { proxy in
                proxy.frame(in: .named(Self.scrollSpace)).maxY < 8
            } action: { titleScrolledAway = $0 }
    }

    private func group(
        _ title: String,
        divided: Bool = true,
        @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(title)
                .font(BGFont.sans(16, weight: .medium))
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 28)
        .overlay(alignment: .top) {
            if divided { BGColor.hairline.frame(height: 1) }
        }
    }

    private var options: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 12) {
                ForEach(FilterAmenity.allCases) { amenity in tile(amenity) }
            }
            .padding(.horizontal, Self.gutter)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Self.gutter)
    }

    private func tile(_ amenity: FilterAmenity) -> some View {
        let isSelected = model.filters.amenities.contains(amenity)
        let shape = RoundedRectangle(cornerRadius: BGRadius.input, style: .continuous)
        return Button {
            model.filters.toggle(amenity)
        } label: {
            VStack(spacing: 10) {
                Image(uiImage: UIImage.bundled(amenity.imageName))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 72, height: 72)
                    .frame(width: 140, height: 133)
                    .background(isSelected ? BGColor.sunken : BGColor.card, in: shape)
                    .overlay(shape.strokeBorder(isSelected ? BGColor.primary : BGColor.secondaryBorder, lineWidth: isSelected ? 2 : 1))
                Text(amenity.label).font(BGFont.sans(14, weight: .medium))
            }
        }
        .buttonStyle(BGPressStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var categories: some View {
        BGSegmented(
            "Type of place",
            options: StayCategory.allCases.map { BGSegmentOption($0, label: $0.label) },
            selection: $model.filters.category
        )
    }

    private var guests: some View {
        HStack(spacing: BGSpace.control) {
            Label("At least", systemImage: "person.2")
                .font(BGFont.sans(16))
            Spacer()
            step("minus", label: "Fewer guests", enabled: model.filters.guests > 1) {
                model.filters.guests -= 1
            }
            Text("\(model.filters.guests)")
                .font(BGFont.sans(16, weight: .medium))
                .monospacedDigit()
                .frame(minWidth: 24)
            step("plus", label: "More guests", enabled: model.filters.guests < StayFilters.maximumGuests) {
                model.filters.guests += 1
            }
        }
    }

    private func step(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 36, height: 36)
                .overlay(Circle().strokeBorder(BGColor.secondaryBorderHover, lineWidth: 1))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(BGPressStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(label)
    }

    private var footer: some View {
        let count = model.matches(in: model.listings).count
        return HStack {
            BGButton("Clear all", variant: .ghost) {
                priceFocus = nil
                model.filters = StayFilters()
            }
            Spacer()
            BGButton(LocalizedStringKey("Show \(count) \(count == 1 ? "stay" : "stays")")) { dismiss() }
        }
        .padding(.leading, 4)
        .padding(.trailing, Self.gutter)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .background {
            BGColor.card
                .shadow(color: .black.opacity(0.14), radius: 12, y: -4)
                .ignoresSafeArea(edges: .bottom)
        }
    }
}
