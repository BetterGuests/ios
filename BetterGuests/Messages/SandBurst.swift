import BetterGuestsUI
import SwiftUI

enum SandTiming {
    static let sweep = 0.56
    static let releaseJitter = 0.08
    static var sweepTotal: Double { sweep + releaseJitter }
    static let pop = 0.22
    static let fade = 0.16
    static let clear = 0.16
    static let shrinkTo = 0.86
    static let maskScale = 2.5
    static let maskClearUntil = 0.45
    static let maskSolidFrom = 0.52
    static var sweepSpan: Double { maskScale - 1 }
    static var softEdge: Double { sweepSpan - (maskScale * (maskClearUntil + maskSolidFrom)) / 2 }

    static func shrink(at elapsed: Double) -> Double {
        1 - (1 - shrinkTo) * min(1, max(0, elapsed / sweep))
    }

    static func maskEdges(at elapsed: Double) -> (clear: Double, solid: Double) {
        let travelled = min(1, max(0, elapsed / sweepTotal)) * sweepSpan
        return (
            maskClearUntil * maskScale - sweepSpan + travelled,
            maskSolidFrom * maskScale - sweepSpan + travelled
        )
    }

    static func collapse(height: CGFloat, atLeast: Double) -> Double {
        max(atLeast, min(0.96, 0.22 + Double(height) * 0.0022))
    }
}

struct SandGrain {
    let x: Double
    let y: Double
    let releaseAt: Double
    let vx: Double
    let vy: Double
    let life: Double
    let size: Double
    let isInk: Bool
    let phase: Double
}

struct SandBurst: Identifiable {
    private static let minimumSpacing = 2.5
    private static let maximumGrains = 2800.0
    private static let driftDegrees = -58.0
    private static let driftSpread = 38.0
    private static let lift = -50.0
    private static let wobble = 3.0
    private static let wobblePeriod = 0.14
    private static let inkChance = 0.45

    let id: String
    let frame: CGRect
    let surface: Color
    let ink: Color
    let grains: [SandGrain]
    let start: Date
    let duration: Double

    init(id: String, frame: CGRect, radius: Double, textInset: CGSize, surface: Color, ink: Color, start: Date) {
        self.id = id
        self.frame = frame
        self.surface = surface
        self.ink = ink
        self.start = start
        grains = Self.grains(size: frame.size, radius: min(radius, frame.height / 2), textInset: textInset)
        duration = grains.reduce(SandTiming.sweep) { max($0, $1.releaseAt + $1.life) }
    }

    private static func grains(size: CGSize, radius: Double, textInset: CGSize) -> [SandGrain] {
        let width = Double(size.width)
        let height = Double(size.height)
        guard width > 0, height > 0 else { return [] }
        let spacing = max(minimumSpacing, (width * height / maximumGrains).squareRoot())
        let text = CGRect(origin: .zero, size: size).insetBy(dx: textInset.width, dy: textInset.height)
        var grains: [SandGrain] = []
        for y in stride(from: spacing / 2, to: height, by: spacing) {
            for x in stride(from: spacing / 2, to: width, by: spacing) {
                let nearestX = min(max(x, radius), width - radius)
                let nearestY = min(max(y, radius), height - radius)
                guard pow(x - nearestX, 2) + pow(y - nearestY, 2) <= radius * radius else { continue }
                let angle = (driftDegrees + Double.random(in: -driftSpread...driftSpread)) * .pi / 180
                let speed = Double.random(in: 30...130)
                let releaseAt = SandTiming.sweep * (x / width + SandTiming.softEdge) / SandTiming.sweepSpan
                    + Double.random(in: 0...SandTiming.releaseJitter)
                let scale = SandTiming.shrink(at: releaseAt)
                let jitter = -spacing / 3...spacing / 3
                grains.append(SandGrain(
                    x: width / 2 + (x + Double.random(in: jitter) - width / 2) * scale,
                    y: height / 2 + (y + Double.random(in: jitter) - height / 2) * scale,
                    releaseAt: releaseAt,
                    vx: cos(angle) * speed,
                    vy: sin(angle) * speed,
                    life: Double.random(in: 0.65...1.1),
                    size: Double.random(in: 1.2...2.6),
                    isInk: text.contains(CGPoint(x: x, y: y)) && Double.random(in: 0..<1) < inkChance,
                    phase: Double.random(in: 0...(2 * .pi))
                ))
            }
        }
        return grains
    }

    func draw(in context: inout GraphicsContext, origin: CGPoint, elapsed: Double) {
        for grain in grains {
            let age = elapsed - grain.releaseAt
            guard age >= 0, age <= grain.life else { continue }
            let progress = age / grain.life
            let x = grain.x + grain.vx * age + sin(grain.phase + age / Self.wobblePeriod) * Self.wobble * progress
            let y = grain.y + grain.vy * age + 0.5 * Self.lift * age * age
            let side = grain.size * (1 - progress * 0.5)
            context.opacity = pow(1 - progress, 1.6)
            context.fill(
                Path(CGRect(x: origin.x + x - side / 2, y: origin.y + y - side / 2, width: side, height: side)),
                with: .color(grain.isInk ? ink : surface)
            )
        }
    }
}

struct SandLayer: View {
    let bursts: [SandBurst]

    var body: some View {
        GeometryReader { proxy in
            let layerOrigin = proxy.frame(in: .global).origin
            if !bursts.isEmpty {
                TimelineView(.animation) { timeline in
                    Canvas { context, _ in
                        for burst in bursts {
                            burst.draw(
                                in: &context,
                                origin: CGPoint(x: burst.frame.minX - layerOrigin.x, y: burst.frame.minY - layerOrigin.y),
                                elapsed: timeline.date.timeIntervalSince(burst.start)
                            )
                        }
                    }
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
