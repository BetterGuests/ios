import BetterGuestsUI
import SwiftUI

enum SearchSection: String, CaseIterable {
    case place = "where"
    case dates = "when"
    case guests = "who"

    var label: String { rawValue.capitalized }

    var title: String {
        switch self {
        case .place: "Where?"
        case .dates: "When’s your trip?"
        case .guests: "Who’s coming?"
        }
    }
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
}

struct SearchSheet: View {
    @Bindable var model: ExploreModel
    @Environment(\.dismiss) private var dismiss

    @State private var section = LaunchOptions.string("section").flatMap(SearchSection.init(rawValue:)) ?? .place
    @State private var place = ""
    @State private var dates = DateSelection()
    @State private var flex = DateFlex.exact
    @State private var guests = GuestCounts()

    var body: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            SheetHeading(title: section.title)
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
                    dates = DateSelection()
                    flex = .exact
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
            dates = model.dates
            flex = model.flex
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
        case .dates:
            RangeCalendar(selection: $dates)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(DateFlex.allCases, id: \.self) { option in
                        BGButton(
                            LocalizedStringKey(option.label),
                            variant: flex == option ? .dark : .secondary,
                            size: .sm
                        ) { flex = option }
                        .accessibilityAddTraits(flex == option ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
        case .guests:
            GuestStepper(guests: $guests)
        }
    }

    private func apply() {
        model.query = place
        model.dates = dates
        model.flex = flex
        model.party = guests
        dismiss()
    }
}
