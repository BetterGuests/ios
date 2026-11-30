import BetterGuestsUI
import SwiftUI

struct TravelStampsRow: View {
    let stamps: [TravelStamp]
    let gutter: CGFloat

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: BGSpace.control) {
                ForEach(Array(stamps.enumerated()), id: \.element.id) { index, stamp in
                    TravelStampView(stamp: stamp, style: StampStyle.cycle[index % StampStyle.cycle.count])
                }
            }
        }
        .contentMargins(.horizontal, gutter, for: .scrollContent)
        .scrollIndicators(.hidden)
        .padding(.horizontal, -gutter)
    }
}

struct StampStyle {
    let outline: StampOutline.Kind
    let color: Color
    let symbol: String
    let tilt: Double

    static let cycle = [
        StampStyle(outline: .hexagon, color: BGColor.accent, symbol: "mountain.2", tilt: -2),
        StampStyle(outline: .ticket, color: BGColor.sandInk, symbol: "building.2", tilt: 1.5),
        StampStyle(outline: .oval, color: BGColor.error, symbol: "sun.horizon", tilt: -1),
        StampStyle(outline: .arch, color: BGColor.ink2, symbol: "tree", tilt: 2),
    ]
}

private struct TravelStampView: View {
    let stamp: TravelStamp
    let style: StampStyle

    var body: some View {
        VStack(spacing: 10) {
            mark
            VStack(spacing: 2) {
                Text(stamp.place).font(BGFont.sans(14))
                Text(stamp.when).font(BGFont.sans(13))
            }
            .foregroundStyle(BGColor.ink2)
            .multilineTextAlignment(.center)
            .lineLimit(2)
        }
        .frame(width: 176)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Travel stamp, \(stamp.place), \(stamp.when)"))
    }

    private var mark: some View {
        ZStack {
            StampOutline(kind: style.outline)
                .stroke(style.color, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
            StampOutline(kind: style.outline)
                .stroke(style.color.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .padding(7)
            VStack(spacing: 8) {
                Text(stamp.city)
                    .font(BGFont.sans(17, weight: .semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .multilineTextAlignment(.center)
                Image(systemName: style.symbol)
                    .font(.system(size: 30, weight: .light))
            }
            .foregroundStyle(style.color)
            .padding(.horizontal, 24)
            .dynamicTypeSize(...DynamicTypeSize.large)
        }
        .frame(width: 172, height: 128)
        .rotationEffect(.degrees(style.tilt))
        .padding(.vertical, 4)
    }
}

struct StampOutline: Shape {
    enum Kind { case hexagon, ticket, oval, arch }

    let kind: Kind

    func path(in rect: CGRect) -> Path {
        let box = rect.insetBy(dx: 2, dy: 2)
        switch kind {
        case .hexagon: return hexagon(box)
        case .ticket: return ticket(box)
        case .oval: return Path(ellipseIn: box)
        case .arch: return arch(box)
        }
    }

    private func hexagon(_ box: CGRect) -> Path {
        let shoulder = box.width * 0.18
        var path = Path()
        path.move(to: CGPoint(x: box.minX + shoulder, y: box.minY))
        path.addLine(to: CGPoint(x: box.maxX - shoulder, y: box.minY))
        path.addLine(to: CGPoint(x: box.maxX, y: box.midY))
        path.addLine(to: CGPoint(x: box.maxX - shoulder, y: box.maxY))
        path.addLine(to: CGPoint(x: box.minX + shoulder, y: box.maxY))
        path.addLine(to: CGPoint(x: box.minX, y: box.midY))
        path.closeSubpath()
        return path
    }

    private func ticket(_ box: CGRect) -> Path {
        let bite = min(box.width, box.height) * 0.12
        var path = Path()
        path.move(to: CGPoint(x: box.minX + bite, y: box.minY))
        path.addLine(to: CGPoint(x: box.maxX - bite, y: box.minY))
        path.addQuadCurve(
            to: CGPoint(x: box.maxX, y: box.minY + bite),
            control: CGPoint(x: box.maxX - bite, y: box.minY + bite)
        )
        path.addLine(to: CGPoint(x: box.maxX, y: box.maxY - bite))
        path.addQuadCurve(
            to: CGPoint(x: box.maxX - bite, y: box.maxY),
            control: CGPoint(x: box.maxX - bite, y: box.maxY - bite)
        )
        path.addLine(to: CGPoint(x: box.minX + bite, y: box.maxY))
        path.addQuadCurve(
            to: CGPoint(x: box.minX, y: box.maxY - bite),
            control: CGPoint(x: box.minX + bite, y: box.maxY - bite)
        )
        path.addLine(to: CGPoint(x: box.minX, y: box.minY + bite))
        path.addQuadCurve(
            to: CGPoint(x: box.minX + bite, y: box.minY),
            control: CGPoint(x: box.minX + bite, y: box.minY + bite)
        )
        path.closeSubpath()
        return path
    }

    private func arch(_ box: CGRect) -> Path {
        let rise = box.height * 0.45
        let foot: CGFloat = 12
        var path = Path()
        path.move(to: CGPoint(x: box.minX, y: box.minY + rise))
        path.addCurve(
            to: CGPoint(x: box.maxX, y: box.minY + rise),
            control1: CGPoint(x: box.minX, y: box.minY - rise / 3),
            control2: CGPoint(x: box.maxX, y: box.minY - rise / 3)
        )
        path.addLine(to: CGPoint(x: box.maxX, y: box.maxY - foot))
        path.addQuadCurve(to: CGPoint(x: box.maxX - foot, y: box.maxY), control: CGPoint(x: box.maxX, y: box.maxY))
        path.addLine(to: CGPoint(x: box.minX + foot, y: box.maxY))
        path.addQuadCurve(to: CGPoint(x: box.minX, y: box.maxY - foot), control: CGPoint(x: box.minX, y: box.maxY))
        path.closeSubpath()
        return path
    }
}
