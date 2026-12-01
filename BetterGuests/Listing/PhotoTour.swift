import BetterGuestsUI
import SwiftUI

struct TourPosition: Identifiable {
    let index: Int

    var id: Int { index }
}

struct RemotePhoto: View {
    let url: URL
    var fill = true

    var body: some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image.resizable().aspectRatio(contentMode: fill ? .fill : .fit)
            } else if phase.error != nil {
                Image(systemName: "photo")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(BGColor.ink3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                BGSkeleton(height: nil, radius: 0)
            }
        }
    }
}

struct PhotoTourView: View {
    let urls: [URL]
    let name: String

    @State private var viewing = LaunchOptions.string("viewer").flatMap(Int.init).map(TourPosition.init)
    @Environment(\.dismiss) private var dismiss

    private static let title = "Photos"
    private static let groupSize = 3
    private static let gutter: CGFloat = 16

    var body: some View {
        VStack(spacing: 0) {
            BGTopBar("Photo tour", isHeading: true, onBack: { dismiss() }, isClose: true)
                .padding(.horizontal, Self.gutter)
                .padding(.vertical, 8)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 32) {
                        tile { withAnimation(BGMotion.card) { proxy.scrollTo(Self.title, anchor: .top) } }
                        section.id(Self.title)
                    }
                    .padding(.horizontal, Self.gutter)
                    .padding(.bottom, 32)
                }
                .scrollIndicators(.hidden)
            }
        }
        .foregroundStyle(BGColor.ink)
        .background(BGColor.ground)
        .fullScreenCover(item: $viewing) { position in
            PhotoViewer(urls: urls, name: name, section: Self.title, start: position.index)
        }
    }

    @ViewBuilder
    private func tile(jump: @escaping () -> Void) -> some View {
        if let first = urls.first {
            Button(action: jump) {
                VStack(alignment: .leading, spacing: 6) {
                    Color.clear
                        .frame(width: 100, height: 75)
                        .overlay { RemotePhoto(url: first) }
                        .clipShape(RoundedRectangle(cornerRadius: BGRadius.chip, style: .continuous))
                    Text(Self.title).font(BGFont.sans(14, weight: .medium))
                    Text("\(urls.count) \(urls.count == 1 ? "photo" : "photos")")
                        .font(BGFont.sans(12))
                        .foregroundStyle(BGColor.ink2)
                }
            }
            .buttonStyle(BGPressStyle())
        }
    }

    private var section: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            Text(Self.title)
                .font(BGFont.sans(28, weight: .medium, relativeTo: .title))
                .tracking(-1.68)
                .accessibilityAddTraits(.isHeader)
            ForEach(rows, id: \.self) { row in
                HStack(spacing: BGSpace.control) {
                    ForEach(row, id: \.self) { photo($0) }
                }
            }
        }
    }

    private var rows: [[Int]] {
        stride(from: 0, to: urls.count, by: Self.groupSize).flatMap { first in
            let pair = Array((first + 1)..<max(first + 1, min(first + Self.groupSize, urls.count)))
            return pair.isEmpty ? [[first]] : [[first], pair]
        }
    }

    private func photo(_ index: Int) -> some View {
        Button { viewing = TourPosition(index: index) } label: {
            Color.clear
                .aspectRatio(3 / 2, contentMode: .fit)
                .overlay { RemotePhoto(url: urls[index]) }
                .background(BGColor.sunken)
                .clipShape(RoundedRectangle(cornerRadius: BGRadius.photo, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: BGRadius.photo, style: .continuous))
        }
        .buttonStyle(BGPressStyle())
        .accessibilityLabel(Text("Open photo \(index + 1) of \(urls.count)"))
    }
}

struct PhotoViewer: View {
    let urls: [URL]
    let name: String
    let section: String

    @State private var slide: Int?
    @Environment(\.dismiss) private var dismiss

    private static let ground = Color(red: 15 / 255, green: 13 / 255, blue: 11 / 255)
    private static let ink = Color(red: 250 / 255, green: 248 / 255, blue: 243 / 255)

    init(urls: [URL], name: String, section: String = "Photos", start: Int) {
        self.urls = urls
        self.name = name
        self.section = section
        _slide = State(initialValue: min(max(start, 0), max(urls.count - 1, 0)))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                BGCloseButton("Close photo viewer", tone: .onDark) { dismiss() }
                Spacer()
                VStack(spacing: 2) {
                    Text(section).font(BGFont.sans(14, weight: .semibold))
                    Text("\((slide ?? 0) + 1) / \(urls.count)")
                        .font(BGFont.sans(13))
                        .monospacedDigit()
                        .opacity(0.7)
                }
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(Array(urls.enumerated()), id: \.offset) { index, url in
                        RemotePhoto(url: url, fill: false)
                            .containerRelativeFrame([.horizontal, .vertical])
                            .accessibilityLabel(Text("\(name), photo \(index + 1) of \(urls.count)"))
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $slide)
            .scrollIndicators(.hidden)
            .padding(.bottom, 24)
        }
        .foregroundStyle(Self.ink)
        .background(Self.ground.ignoresSafeArea())
    }
}
