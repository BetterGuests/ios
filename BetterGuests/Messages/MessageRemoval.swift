import BetterGuestsUI
import Observation
import SwiftUI

struct Departure {
    let leavesNote: Bool
    var isCleared = false
    var isFaded = false
    var popScale = 1.0
    var sweepStart: Date?
    var rowHeight: CGFloat?
    var headingHeight: CGFloat?
    var headingIsGone = false
}

@MainActor
@Observable
final class MessageRemovals {
    static let noteHeight: CGFloat = 19
    static let rowSpacing: CGFloat = 6

    private(set) var departures: [String: Departure] = [:]
    private(set) var bursts: [SandBurst] = []
    @ObservationIgnored var bubbleFrames: [String: CGRect] = [:]
    @ObservationIgnored var rowHeights: [String: CGFloat] = [:]
    @ObservationIgnored var headingHeights: [String: CGFloat] = [:]

    var leaving: [String: Bool] { departures.mapValues(\.leavesNote) }

    func vanish(
        _ id: String,
        leavesNote: Bool,
        audible: Bool,
        emptiesDay: Bool,
        look: (surface: Color, ink: Color),
        reduceMotion: Bool,
        onSweep: () -> Void
    ) async {
        guard departures[id] == nil else { return }
        departures[id] = Departure(leavesNote: leavesNote)
        withAnimation(.timingCurve(0.4, 0, 1, 1, duration: SandTiming.clear)) {
            departures[id]?.isCleared = true
        }
        await pause(SandTiming.clear)

        let frame = bubbleFrames[id] ?? .zero
        let isOnScreen = frame.width > 0 && frame.maxY > 0
        if reduceMotion || !isOnScreen {
            withAnimation(.linear(duration: SandTiming.fade)) { departures[id]?.isFaded = true }
            await pause(SandTiming.fade)
            onSweep()
            let closing = closeGap(id, emptiesDay: emptiesDay, atLeast: reduceMotion ? nil : 0.22)
            await pause(closing)
            return
        }

        await pop(id)
        let burst = SandBurst(
            id: id,
            frame: bubbleFrames[id] ?? frame,
            radius: 18,
            textInset: CGSize(width: 14, height: 10),
            surface: look.surface,
            ink: look.ink,
            start: .now
        )
        if audible { SandSound.shared.play(seconds: burst.duration) }
        bursts.append(burst)
        departures[id]?.sweepStart = burst.start
        onSweep()
        let closing = closeGap(id, emptiesDay: emptiesDay, atLeast: SandTiming.sweepTotal)
        await pause(max(burst.duration, closing))
        bursts.removeAll { $0.id == id }
    }

    func finish(_ id: String) {
        departures[id] = nil
    }

    private func pop(_ id: String) async {
        let rise = SandTiming.pop * 0.45
        withAnimation(.timingCurve(0.34, 1.56, 0.64, 1, duration: rise)) { departures[id]?.popScale = 1.08 }
        await pause(rise)
        let settle = SandTiming.pop - rise
        withAnimation(.timingCurve(0.34, 1.56, 0.64, 1, duration: settle)) { departures[id]?.popScale = 1 }
        await pause(settle)
    }

    private func closeGap(_ id: String, emptiesDay: Bool, atLeast: Double?) -> Double {
        let height = rowHeights[id] ?? 0
        let duration = atLeast.map { SandTiming.collapse(height: height, atLeast: $0) } ?? SandTiming.fade
        departures[id]?.rowHeight = height
        if emptiesDay { departures[id]?.headingHeight = headingHeights[id] }
        let target = departures[id]?.leavesNote == true ? Self.noteHeight : 0
        Task { @MainActor in
            withAnimation(.timingCurve(0.37, 0, 0.23, 1, duration: duration)) {
                departures[id]?.rowHeight = target
                if emptiesDay {
                    departures[id]?.headingHeight = 0
                    departures[id]?.headingIsGone = true
                }
            }
        }
        return duration
    }

    private func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }
}

struct VanishingBubble: ViewModifier {
    let departure: Departure?

    func body(content: Content) -> some View {
        if let start = departure?.sweepStart {
            TimelineView(.animation) { timeline in
                let elapsed = timeline.date.timeIntervalSince(start)
                let edges = SandTiming.maskEdges(at: elapsed)
                content
                    .mask {
                        if elapsed < SandTiming.sweepTotal {
                            LinearGradient(
                                colors: [.clear, .black],
                                startPoint: UnitPoint(x: edges.clear, y: 0.5),
                                endPoint: UnitPoint(x: edges.solid, y: 0.5)
                            )
                        } else {
                            Color.clear
                        }
                    }
                    .scaleEffect(SandTiming.shrink(at: elapsed))
            }
        } else {
            content
                .scaleEffect(departure?.popScale ?? 1)
                .opacity(departure?.isFaded == true ? 0 : 1)
        }
    }
}

extension View {
    func clearedAway(_ departure: Departure?) -> some View {
        let isCleared = departure?.isCleared == true
        return scaleEffect(isCleared ? 0.6 : 1).opacity(isCleared ? 0 : 1)
    }

    func collapsing(to height: CGFloat?, fades: Bool = false) -> some View {
        frame(height: height, alignment: .top)
            .padding(.bottom, height == 0 ? -MessageRemovals.rowSpacing : 0)
            .opacity(fades ? 0 : 1)
    }
}

struct RemovalNote: View {
    let author: String
    @State private var isSettled = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text("\(author) deleted a message")
            .font(BGFont.sans(13))
            .italic()
            .foregroundStyle(BGColor.ink3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: MessageRemovals.noteHeight, alignment: .leading)
            .padding(.leading, 44)
            .opacity(isSettled || reduceMotion ? 1 : 0)
            .offset(y: isSettled || reduceMotion ? 0 : -6)
            .onAppear {
                withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.26)) { isSettled = true }
            }
    }
}
