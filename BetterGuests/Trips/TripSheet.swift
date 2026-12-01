import BetterGuestsUI
import SwiftUI

enum TripSheetDetent: String, CaseIterable {
    case peek, half, full

    static let peekHeight: CGFloat = 88
    private static let halfShare: CGFloat = 0.56
    private static let topGap: CGFloat = 8

    func height(in available: CGFloat) -> CGFloat {
        switch self {
        case .peek: Self.peekHeight
        case .half: max(Self.peekHeight, available * Self.halfShare)
        case .full: max(Self.peekHeight, available - Self.topGap)
        }
    }

    static func nearest(to height: CGFloat, in available: CGFloat) -> TripSheetDetent {
        allCases.min { abs($0.height(in: available) - height) < abs($1.height(in: available) - height) } ?? .half
    }

    var taller: TripSheetDetent { self == .peek ? .half : .full }
    var shorter: TripSheetDetent { self == .full ? .half : .peek }

    var spoken: String {
        switch self {
        case .peek: "Collapsed"
        case .half: "Half open"
        case .full: "Open"
        }
    }
}

struct TripSheet<Header: View, Content: View>: View {
    @Binding var detent: TripSheetDetent
    let available: CGFloat
    let bottomInset: CGFloat
    @ViewBuilder let header: Header
    @ViewBuilder let content: Content

    @GestureState(resetTransaction: Transaction(animation: Self.settle)) private var pull: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    private static var fadeDistance: CGFloat { 80 }
    private static var settle: Animation { .spring(response: 0.34, dampingFraction: 0.86) }

    private var height: CGFloat {
        let wanted = detent.height(in: available) - pull
        return min(max(wanted, TripSheetDetent.peekHeight), TripSheetDetent.full.height(in: available))
    }

    private var contentOpacity: Double {
        min(max((height - TripSheetDetent.peekHeight) / Self.fadeDistance, 0), 1)
    }

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: BGRadius.sheet,
            topTrailingRadius: BGRadius.sheet,
            style: .continuous
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                grabPill
                header
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .gesture(drag)
            content
                .opacity(contentOpacity)
                .scrollDisabled(detent != .full)
                .highPriorityGesture(drag, including: detent == .full ? .subviews : .all)
        }
        .frame(height: height + bottomInset, alignment: .top)
        .background(BGColor.ground, in: shape)
        .clipShape(shape)
        .shadow(color: .black.opacity(0.16), radius: 18, y: -4)
        .padding(.bottom, -bottomInset)
    }

    private var grabPill: some View {
        Capsule()
            .fill(BGColor.ink3.opacity(0.45))
            .frame(width: 36, height: 5)
            .frame(maxWidth: .infinity)
            .accessibilityElement()
            .accessibilityLabel("Trips panel")
            .accessibilityValue(detent.spoken)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: move(to: detent.taller)
                case .decrement: move(to: detent.shorter)
                @unknown default: break
                }
            }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .updating($pull) { value, state, _ in
                state = value.translation.height
            }
            .onEnded { value in
                let thrown = detent.height(in: available) - value.predictedEndTranslation.height
                move(to: .nearest(to: thrown, in: available))
            }
    }

    private func move(to next: TripSheetDetent) {
        withAnimation(reducesMotion ? nil : Self.settle) { detent = next }
    }
}
