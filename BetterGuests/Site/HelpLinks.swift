import BetterGuestsUI
import SwiftUI

private enum HelpList: String, Identifiable {
    case howItWorks, legal

    var id: String { rawValue }
}

struct HelpLinks: View {
    @State private var page = LaunchOptions.string("page").flatMap { path in
        SitePage.information.first { $0.path == "/" + path }
    }
    @State private var list = LaunchOptions.string("helplist").flatMap(HelpList.init(rawValue:))

    var body: some View {
        VStack(spacing: 0) {
            BGRow("Help and support", action: { page = .help }) { Image(systemName: "questionmark.circle") }
            BGRow("How it works", action: { list = .howItWorks }) { Image(systemName: "lightbulb") }
            BGRow("Trust and safety", action: { page = .trust }) { Image(systemName: "checkmark.shield") }
            BGRow("Legal", action: { list = .legal }) { Image(systemName: "doc.text") }
        }
        .sheet(item: $page) { SitePageView(page: $0) }
        .sheet(item: $list) { list in
            switch list {
            case .howItWorks: HowItWorksSheet()
            case .legal: LegalSheet()
            }
        }
    }
}

private struct HelpSheet<Rows: View>: View {
    let title: String
    @ViewBuilder let rows: Rows

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BGSpace.control) {
                BGTopBar(title, isHeading: true, onBack: { dismiss() }, isClose: true)
                VStack(spacing: 0) { rows }
            }
            .padding(BGSpace.card)
        }
        .presentationBackground(BGColor.ground)
        .presentationCornerRadius(BGRadius.sheet)
        .presentationDragIndicator(.visible)
    }
}

private struct HowItWorksSheet: View {
    @State private var guide: Guide?

    private static let guides = [Guide.verification, Guide.cashback, Guide.disputes]

    var body: some View {
        HelpSheet(title: "How it works") {
            ForEach(Self.guides) { item in
                BGRow(item.title, action: { guide = item })
            }
        }
        .sheet(item: $guide) { GuideSheet(guide: $0) }
    }
}

private struct LegalSheet: View {
    @State private var page: SitePage?

    var body: some View {
        HelpSheet(title: "Legal") {
            ForEach(SitePage.legal) { item in
                BGRow(item.title, action: { page = item })
            }
        }
        .sheet(item: $page) { SitePageView(page: $0) }
    }
}
