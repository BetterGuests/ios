import BetterGuestsUI
import SwiftUI

struct TaskOutline: View {
    let taskKey: String

    var body: some View {
        Canvas { context, size in
            let box = TaskOutlineArt.box
            let scale = min(size.width / box.width, size.height / box.height)
            let fit = CGAffineTransform(
                translationX: (size.width - box.width * scale) / 2,
                y: (size.height - box.height * scale) / 2
            ).scaledBy(x: scale, y: scale)
            let art = TaskOutlineArt(taskKey: taskKey)
            for part in art.parts {
                context.opacity = part.isThin ? 0.8 : 1
                context.stroke(
                    part.path.applying(fit),
                    with: .color(BGColor.sandInk),
                    style: StrokeStyle(lineWidth: part.isThin ? 1.1 : 1.6, lineCap: .round, lineJoin: .round, dash: [3, 3])
                )
            }
            if let label = art.label {
                context.opacity = 1
                context.draw(
                    Text(label.text)
                        .font(.system(size: label.size * scale, weight: .medium))
                        .foregroundStyle(BGColor.sandInk),
                    at: label.baseline.applying(fit),
                    anchor: UnitPoint(x: 0.5, y: 0.8)
                )
            }
        }
        .accessibilityHidden(true)
    }
}

struct TaskOutlineArt {
    struct Part {
        let path: Path
        let isThin: Bool
    }

    struct Label {
        let text: String
        let baseline: CGPoint
        let size: CGFloat
    }

    static let box = CGSize(width: 300, height: 400)

    let parts: [Part]
    var label: Label?

    init(taskKey: String) {
        switch taskKey {
        case "run_dishwasher":
            parts = [
                Self.line("M30 70h240"),
                Self.rect(50, 78, 200, 190, 8),
                Self.line("M50 268l-26 96h252l-26-96"),
                Self.line("M66 128h168M66 210h168"),
            ]
                + [80, 104, 128, 152, 176, 200, 224].map { Self.thin("M\($0) 128v-26M\($0) 210v-30") }
                + [
                    Self.circle(104, 104, 12, isThin: true),
                    Self.circle(190, 186, 16, isThin: true),
                    Self.thin("M60 330h180"),
                ]
        case "empty_fridge":
            parts = [
                Self.rect(48, 30, 150, 340, 10),
                Self.line("M198 34l70 26v290l-70 20"),
                Self.line("M60 110h126M60 180h126M60 250h126M60 310h126"),
                Self.thin("M212 120l42 12M212 200l42 10M212 280l42 8"),
                Self.circle(122, 52, 6, isThin: true),
            ]
        case "wipe_counters":
            parts = [
                Self.line("M20 120h260"),
                Self.thin("M20 150h260"),
                Self.line("M20 210l40-50h180l40 50z"),
                Self.line("M20 210v150h260V210"),
                Self.thin("M100 220v140M200 220v140"),
                Self.thin("M84 290h8M208 290h8"),
                Self.thin("M200 120v-40h40"),
            ]
        case "strip_beds":
            parts = [
                Self.rect(70, 52, 160, 60, 12),
                Self.line("M64 112h172l34 190H30z"),
                Self.thin("M30 302v40M270 302v40M30 342h240"),
                Self.thin("M84 150h132M76 200h148M68 250h164"),
                Self.line("M214 318l10 64h52l10-64z"),
                Self.thin("M220 318c10-18 26-6 34-20 8 10 20 4 30 20"),
            ]
        case "towels_in_hamper":
            parts = [
                Self.line("M66 150h168l-24 220H90z"),
                Self.thin("M70 186h160"),
                Self.line("M80 150c10-40 50-50 70-22 22-36 64-24 72 22"),
                Self.thin("M110 150c8-20 30-24 40-10M160 150c6-14 26-18 36-4"),
            ]
                + [108, 150, 192].map { Self.thin("M\($0) 200v150") }
        case "take_out_trash":
            parts = [
                Self.line("M70 140h160l-16 230H86z"),
                Self.line("M64 128h172v12H64z"),
                Self.line("M64 128l20-92h160l-8 92"),
                Self.thin("M104 140c10 24 82 24 92 0"),
                Self.thin("M136 128c4-14 24-14 28 0"),
                Self.circle(98, 376, 10, isThin: true),
                Self.circle(202, 376, 10, isThin: true),
            ]
        case "lights_thermostat":
            parts = [
                Self.rect(60, 90, 180, 220, 24),
                Self.circle(150, 200, 70),
                Self.circle(150, 200, 52, isThin: true),
                Self.thin("M110 290h80"),
            ]
            label = Label(text: "72°", baseline: CGPoint(x: 150, y: 214), size: 40)
        default:
            parts = [Self.line("M30 80V40h40M230 40h40v40M270 320v40h-40M70 360H30v-40")]
        }
    }

    private static func line(_ data: String) -> Part {
        Part(path: SVGPath.path(data), isThin: false)
    }

    private static func thin(_ data: String) -> Part {
        Part(path: SVGPath.path(data), isThin: true)
    }

    private static func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> Part {
        Part(
            path: Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: radius, style: .circular),
            isThin: false
        )
    }

    private static func circle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, isThin: Bool = false) -> Part {
        Part(
            path: Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
            isThin: isThin
        )
    }
}

enum SVGPath {
    private static let valueCounts: [Character: Int] = ["m": 2, "l": 2, "h": 1, "v": 1, "c": 6, "s": 4, "z": 0]

    static func path(_ data: String) -> Path {
        var path = Path()
        var point = CGPoint.zero
        var start = CGPoint.zero
        var lastControl: CGPoint?
        for match in data.matches(of: /([A-Za-z])([^A-Za-z]*)/) {
            guard let command = match.output.1.first,
                  let count = valueCounts[Character(command.lowercased())] else { continue }
            if count == 0 {
                path.closeSubpath()
                point = start
                lastControl = nil
                continue
            }
            let values = match.output.2.matches(of: /-?\d*\.?\d+/).compactMap { Double($0.output) }
            for first in stride(from: 0, through: values.count - count, by: count) {
                let group = Array(values[first..<first + count])
                let origin = command.isLowercase ? point : .zero
                func at(_ index: Int) -> CGPoint {
                    CGPoint(x: origin.x + group[index], y: origin.y + group[index + 1])
                }
                var control: CGPoint?
                switch Character(command.lowercased()) {
                case "m" where first == 0:
                    point = at(0)
                    start = point
                    path.move(to: point)
                case "m", "l":
                    point = at(0)
                    path.addLine(to: point)
                case "h":
                    point.x = origin.x + group[0]
                    path.addLine(to: point)
                case "v":
                    point.y = origin.y + group[0]
                    path.addLine(to: point)
                case "c":
                    control = at(2)
                    let end = at(4)
                    path.addCurve(to: end, control1: at(0), control2: at(2))
                    point = end
                case "s":
                    let mirrored = lastControl.map { CGPoint(x: 2 * point.x - $0.x, y: 2 * point.y - $0.y) } ?? point
                    control = at(0)
                    let end = at(2)
                    path.addCurve(to: end, control1: mirrored, control2: at(0))
                    point = end
                default:
                    break
                }
                lastControl = control
            }
        }
        return path
    }
}
