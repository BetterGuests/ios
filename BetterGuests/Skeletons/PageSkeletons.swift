import BetterGuestsUI
import SwiftUI

struct SkeletonText: View {
    var width: CGFloat?
    let line: CGFloat

    var body: some View {
        BGSkeleton(width: width, height: (line * 0.66).rounded(), radius: 6)
            .frame(height: line)
    }
}

private struct SkeletonPill: View {
    var width: CGFloat?
    var height: CGFloat = 52

    var body: some View {
        BGSkeleton(width: width, height: height, radius: height / 2)
    }
}

private extension View {
    func loadingGroup(_ label: String) -> some View {
        accessibilityElement(children: .ignore).accessibilityLabel(Text(label))
    }
}

struct TripListSkeleton: View {
    var body: some View {
        VStack(spacing: 16) {
            ForEach(0..<3, id: \.self) { _ in row }
        }
        .loadingGroup("Loading trips")
    }

    private var row: some View {
        HStack(spacing: 18) {
            BGSkeleton(width: 112, height: 112, radius: BGRadius.nested)
            VStack(alignment: .leading, spacing: 3) {
                SkeletonText(width: 160, line: 22)
                SkeletonText(width: 112, line: 18)
                SkeletonText(width: 96, line: 18)
                SkeletonPill(width: 88, height: 22).padding(.top, 5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .liftedCard(radius: BGRadius.card)
    }
}

struct ConversationListSkeleton: View {
    var body: some View {
        VStack(spacing: 10) {
            ForEach(0..<4, id: \.self) { _ in row }
        }
        .loadingGroup("Loading messages")
    }

    private var row: some View {
        HStack(spacing: 14) {
            BGSkeleton(width: 52, height: 52, radius: 8)
                .frame(width: 60, height: 60, alignment: .topLeading)
            VStack(alignment: .leading, spacing: 2) {
                SkeletonText(width: 130, line: 20)
                SkeletonText(width: 170, line: 16)
                SkeletonText(width: 110, line: 16)
                SkeletonText(width: 200, line: 19)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(BGColor.card, in: RoundedRectangle(cornerRadius: BGRadius.chip, style: .continuous))
    }
}

struct NotificationListSkeleton: View {
    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<5, id: \.self) { _ in row }
        }
        .loadingGroup("Loading notifications")
    }

    private var row: some View {
        HStack(alignment: .top, spacing: 12) {
            Color.clear.frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 4) {
                SkeletonText(width: 180, line: 20)
                SkeletonText(width: 250, line: 18)
                SkeletonText(width: 90, line: 17)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { BGColor.hairline.frame(height: 1) }
    }
}

struct ThreadSkeleton: View {
    private static let bubbles: [(width: CGFloat, height: CGFloat, isMine: Bool)] = [
        (220, 56, false), (170, 40, true), (140, 40, false), (230, 56, true), (180, 40, false),
    ]

    var body: some View {
        VStack(spacing: 8) {
            ForEach(Array(Self.bubbles.enumerated()), id: \.offset) { _, bubble in
                BGSkeleton(width: bubble.width, height: bubble.height, radius: 18)
                    .frame(maxWidth: .infinity, alignment: bubble.isMine ? .trailing : .leading)
            }
        }
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .loadingGroup("Loading conversation")
    }
}

struct ReviewListSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                BGSkeleton(width: 44, height: 44, radius: 22)
                VStack(alignment: .leading, spacing: 2) {
                    SkeletonText(width: 120, line: 18)
                    SkeletonText(width: 150, line: 16)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                SkeletonText(line: 19)
                SkeletonText(width: 220, line: 19)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .loadingGroup("Loading reviews")
    }
}

struct PriceSkeleton: View {
    var body: some View {
        VStack(spacing: 10) {
            line(label: 150, value: 64)
            line(label: 96, value: 56)
            BGDivider()
            line(label: 80, value: 72)
        }
        .loadingGroup("Getting your price")
    }

    private func line(label: CGFloat, value: CGFloat) -> some View {
        HStack {
            SkeletonText(width: label, line: 17)
            Spacer(minLength: 0)
            SkeletonText(width: value, line: 17)
        }
    }
}
