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
            BGSkeleton(width: 112, height: 112, radius: 8)
            VStack(alignment: .leading, spacing: 3) {
                SkeletonText(width: 160, line: 22)
                SkeletonText(width: 112, line: 18)
                SkeletonText(width: 96, line: 18)
                SkeletonPill(width: 88, height: 22).padding(.top, 5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .liftedCard(radius: BGRadius.chip)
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

struct HostingSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: BGSpace.card) {
            VStack(alignment: .leading, spacing: 10) {
                strip(count: 5, spacing: 12) {
                    VStack(spacing: 6) {
                        BGSkeleton(width: 76, height: 76, radius: BGRadius.card)
                        SkeletonText(width: 56, line: 15)
                    }
                    .frame(width: 80)
                }
                SkeletonText(width: 112, line: 32)
            }
            VStack(alignment: .leading, spacing: BGSpace.control) {
                SkeletonText(width: 150, line: 23)
                strip(count: 7, spacing: 8) {
                    BGSkeleton(width: 48, height: 68, radius: 16)
                }
                VStack(alignment: .leading, spacing: 4) {
                    SkeletonText(width: 130, line: 20)
                    SkeletonText(width: 100, line: 18)
                    SkeletonText(width: 180, line: 17)
                }
                .padding(BGSpace.control)
                .frame(maxWidth: .infinity, alignment: .leading)
                .liftedCard(radius: BGRadius.card)
            }
        }
        .loadingGroup("Loading hosting")
    }

    private func strip<Item: View>(count: Int, spacing: CGFloat, @ViewBuilder item: @escaping () -> Item) -> some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: spacing) {
                ForEach(0..<count, id: \.self) { _ in item() }
            }
        }
        .scrollDisabled(true)
        .scrollClipDisabled()
        .scrollIndicators(.hidden)
    }
}

struct HostListingCardSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            BGSkeleton(height: nil, radius: BGRadius.photo)
                .aspectRatio(20 / 19, contentMode: .fit)
            SkeletonText(width: 150, line: 17)
            SkeletonText(width: 110, line: 16)
        }
        .frame(width: 220, alignment: .leading)
        .loadingGroup("Loading listings")
    }
}

struct ChorePhotosSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            SkeletonText(width: 140, line: 28)
            VStack(alignment: .leading, spacing: 0) {
                SkeletonText(line: 19)
                SkeletonText(width: 220, line: 19)
            }
            VStack(alignment: .leading, spacing: 0) {
                BGSkeleton(height: nil, radius: BGRadius.photo)
                    .aspectRatio(4 / 3, contentMode: .fit)
                VStack(alignment: .leading, spacing: 10) {
                    SkeletonText(width: 160, line: 23)
                    SkeletonText(width: 210, line: 18)
                    HStack(spacing: 10) {
                        SkeletonPill(width: 100, height: 48)
                        SkeletonPill(width: 96, height: 48)
                    }
                }
                .padding(.top, 14)
            }
            HStack {
                SkeletonText(width: 150, line: 19)
                Spacer(minLength: 0)
                SkeletonText(width: 96, line: 19)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .loadingGroup("Loading chore photos")
    }
}

struct BookingRequestsSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            VStack(alignment: .leading, spacing: 0) {
                SkeletonText(line: 19)
                SkeletonText(width: 120, line: 19)
            }
            card
                .frame(maxWidth: BookingRequestsView.deckWidth)
                .frame(maxWidth: .infinity)
        }
        .loadingGroup("Loading booking requests")
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 6) {
                SkeletonText(width: 160, line: 31)
                SkeletonText(width: 110, line: 18)
            }
            SkeletonText(width: 120, line: 18)
            SkeletonText(width: 210, line: 23)
            SkeletonText(width: 140, line: 18)
            VStack(alignment: .leading, spacing: 0) {
                SkeletonText(line: 18)
                SkeletonText(width: 180, line: 18)
            }
            choices
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            BGShadow.rest(RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous).fill(BGColor.card))
        }
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                SkeletonPill(height: 48)
                SkeletonPill(height: 48)
            }
            .padding(.top, 14)
            SkeletonText(width: 200, line: 17)
                .frame(maxWidth: .infinity)
            SkeletonText(width: 52, line: 36)
            HStack(spacing: 8) {
                SkeletonPill(width: 104, height: 48)
                SkeletonPill(width: 72, height: 48)
            }
        }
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
