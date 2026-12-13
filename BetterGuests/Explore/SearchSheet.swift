import BetterGuestsUI
import SwiftUI

enum SearchSection: String, CaseIterable {
    case place = "where"
    case dates = "when"
    case guests = "who"

    var label: String { rawValue.capitalized }
}

struct SearchSheet: View {
    @Bindable var model: ExploreModel
    @Environment(\.dismiss) private var dismiss

    @State private var section = LaunchOptions.string("section").flatMap(SearchSection.init(rawValue:)) ?? .place
    @State private var place = ""
    @State private var when = SearchWhen()
    @State private var guests = GuestCounts()
    @State private var suggestions: [DestinationSuggestion] = []

    var body: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            SheetHeading(title: section.label)
            BGSegmented(
                "Search sections",
                options: SearchSection.allCases.map { BGSegmentOption($0, label: $0.label) },
                selection: $section
            )
            panel
            Spacer(minLength: 0)
            HStack {
                BGButton("Clear all", variant: .ghost) {
                    place = ""
                    when = SearchWhen()
                    guests = GuestCounts()
                }
                Spacer()
                BGButton("Search", systemImage: "magnifyingglass", action: apply)
            }
        }
        .foregroundStyle(BGColor.ink)
        .padding(BGSpace.card)
        .presentationBackground(BGColor.ground)
        .presentationCornerRadius(BGRadius.sheet)
        .presentationDragIndicator(.visible)
        .onAppear {
            place = model.query
            when = model.when
            guests = model.party
        }
    }

    @ViewBuilder
    private var panel: some View {
        switch section {
        case .place:
            BGTextField("Where", text: $place)
                .submitLabel(.search)
                .onSubmit(apply)
                .task(id: place) {
                    try? await Task.sleep(for: .milliseconds(250))
                    guard !Task.isCancelled else { return }
                    suggestions = await model.suggestDestinations(place)
                }
            if !suggestions.isEmpty {
                blockTitle("Places with stays")
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(suggestions) { suggestion in placeRow(suggestion) }
                    }
                }
                .scrollIndicators(.hidden)
            }
        case .dates:
            BGSegmented(
                "Date mode",
                options: DateMode.allCases.map { BGSegmentOption($0, label: $0.label) },
                selection: $when.mode
            )
            if when.mode == .dates {
                RangeCalendar(selection: $when.dates)
                chips(DateFlex.allCases, label: \.label, isOn: { when.flex == $0 }) { when.flex = $0 }
            } else {
                flexible
            }
        case .guests:
            GuestStepper(guests: $guests)
        }
    }

    private var flexible: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BGSpace.control) {
                blockTitle("Stay for a")
                chips(StayLength.allCases, label: \.label, isOn: { when.length == $0 }) { when.length = $0 }
                blockTitle("Go any time in")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(MonthTile.upcoming()) { tile in monthTile(tile) }
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func placeRow(_ suggestion: DestinationSuggestion) -> some View {
        Button {
            place = suggestion.name
            apply()
        } label: {
            HStack {
                Image(systemName: "mappin.and.ellipse")
                    .font(.system(size: 16, weight: .light))
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(suggestion.title).font(BGFont.sans(16, weight: .medium))
                    Text(suggestion.staysLabel).font(BGFont.sans(13)).foregroundStyle(BGColor.ink2)
                }
                Spacer()
            }
            .foregroundStyle(BGColor.ink)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(BGPressStyle())
    }

    private func blockTitle(_ text: String) -> some View {
        Text(text).font(BGFont.sans(14, weight: .medium)).accessibilityAddTraits(.isHeader)
    }

    private func chips<Option: Hashable>(
        _ options: [Option],
        label: KeyPath<Option, String>,
        isOn: @escaping (Option) -> Bool,
        pick: @escaping (Option) -> Void
    ) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(options, id: \.self) { option in
                    BGButton(
                        LocalizedStringKey(option[keyPath: label]),
                        variant: isOn(option) ? .dark : .secondary,
                        size: .sm
                    ) { pick(option) }
                    .accessibilityAddTraits(isOn(option) ? .isSelected : [])
                }
            }
            .padding(.vertical, 4)
        }
        .scrollIndicators(.hidden)
    }

    private func monthTile(_ tile: MonthTile) -> some View {
        let isOn = when.months.contains(tile.month)
        let shape = RoundedRectangle(cornerRadius: BGRadius.chip, style: .continuous)
        return Button { when.toggle(month: tile.month) } label: {
            VStack(spacing: 2) {
                Image(systemName: "calendar").font(.system(size: 14, weight: .light))
                Text(tile.label).font(BGFont.sans(13, weight: .medium))
                Text(String(tile.year)).font(BGFont.sans(11)).foregroundStyle(BGColor.ink2)
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 66)
            .background(isOn ? BGColor.sunken : BGColor.card, in: shape)
            .overlay { shape.strokeBorder(isOn ? BGColor.ink : BGColor.hairline, lineWidth: isOn ? 2 : 1) }
        }
        .buttonStyle(BGPressStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func apply() {
        model.query = place
        model.when = when
        model.party = guests
        dismiss()
    }
}
