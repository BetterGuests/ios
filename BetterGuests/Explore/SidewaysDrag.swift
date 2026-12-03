import SwiftUI
import UIKit

extension View {
    @ViewBuilder
    func sidewaysDrag(
        isEnabled: Bool = true,
        onMove: @escaping (CGFloat) -> Void,
        onEnd: @escaping (CGFloat?) -> Void
    ) -> some View {
        if #available(iOS 18.0, *) {
            gesture(SidewaysPan(isEnabled: isEnabled, onMove: onMove, onEnd: onEnd))
        } else {
            modifier(SidewaysDragFallback(isEnabled: isEnabled, onMove: onMove, onEnd: onEnd))
        }
    }
}

struct TapOnly<Content: View>: View {
    private let action: () -> Void
    private let content: (@escaping () -> Void) -> Content

    @State private var strayed = false

    init(_ action: @escaping () -> Void, @ViewBuilder content: @escaping (@escaping () -> Void) -> Content) {
        self.action = action
        self.content = content
    }

    var body: some View {
        content { if !strayed { action() } }
            .sidewaysDrag(
                onMove: { _ in strayed = true },
                onEnd: { _ in Task { strayed = false } }
            )
    }
}

@available(iOS 18.0, *)
private struct SidewaysPan: UIGestureRecognizerRepresentable {
    let isEnabled: Bool
    let onMove: (CGFloat) -> Void
    let onEnd: (CGFloat?) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        pan.isEnabled = isEnabled
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) {
        pan.isEnabled = isEnabled
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let across = pan.translation(in: pan.view?.window).x
        switch pan.state {
        case .began, .changed: onMove(across)
        case .ended: onEnd(across)
        case .cancelled, .failed: onEnd(nil)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: pan.view?.window)
            return abs(velocity.x) > abs(velocity.y)
        }
    }
}

private struct SidewaysDragFallback: ViewModifier {
    let isEnabled: Bool
    let onMove: (CGFloat) -> Void
    let onEnd: (CGFloat?) -> Void

    @State private var lock: Lock?
    @GestureState private var isTouching = false

    private static let slop: CGFloat = 8

    private struct Lock {
        let start: CGPoint
        let isAcross: Bool
    }

    func body(content: Content) -> some View {
        content
            .simultaneousGesture(drag, including: isEnabled ? .all : .subviews)
            .onChange(of: isTouching) {
                if !isTouching { Task { onEnd(nil) } }
            }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: Self.slop, coordinateSpace: .global)
            .updating($isTouching) { _, touching, _ in touching = true }
            .onChanged { drag in
                if lock?.start != drag.startLocation {
                    let isAcross = abs(drag.translation.width) > abs(drag.translation.height)
                    lock = Lock(start: drag.startLocation, isAcross: isAcross)
                }
                if lock?.isAcross == true { onMove(drag.translation.width) }
            }
            .onEnded { drag in
                if lock?.start == drag.startLocation && lock?.isAcross == true {
                    onEnd(drag.translation.width)
                }
            }
    }
}
