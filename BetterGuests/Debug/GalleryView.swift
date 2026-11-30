#if DEBUG
import BetterGuestsUI
import SwiftUI

struct GalleryView: View {
    var onClose: (() -> Void)?

    @State private var anchor: GallerySection? = GallerySection.fromLaunchArguments()

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: BGSpace.group) {
                    BGTopBar("Components", isHeading: true, onBack: onClose, isClose: true)
                    ForEach(GallerySection.allCases) { section in
                        VStack(alignment: .leading, spacing: BGSpace.control) {
                            Text(section.title)
                                .font(BGFont.sans(13, weight: .medium))
                                .foregroundStyle(BGColor.ink3)
                            content(for: section)
                        }
                        .id(section)
                    }
                }
                .padding(.horizontal, GallerySection.gutter)
                .padding(.bottom, BGSpace.group)
            }
            .background(BGColor.ground)
            .scrollDismissesKeyboard(.interactively)
            .task {
                if let anchor { proxy.scrollTo(anchor, anchor: .top) }
            }
        }
    }

    @ViewBuilder
    private func content(for section: GallerySection) -> some View {
        switch section {
        case .buttons: ButtonsSection()
        case .fields: FieldsSection()
        case .selection: SelectionSection()
        case .navigation: NavigationSection()
        case .rows: RowsSection()
        case .listings: ListingsSection()
        case .stays: StaysSection()
        case .loading: BGRowSkeleton(gutter: GallerySection.gutter)
        case .account: AccountSection()
        case .tasks: TasksSection()
        }
    }
}

enum GallerySection: String, CaseIterable, Identifiable {
    case buttons, fields, selection, navigation, rows, listings, stays, loading, account, tasks

    static let gutter: CGFloat = 16

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    static func fromLaunchArguments() -> GallerySection? {
        UserDefaults.standard.string(forKey: "section").flatMap(GallerySection.init(rawValue:))
    }
}

#Preview {
    GalleryView()
}
#endif
