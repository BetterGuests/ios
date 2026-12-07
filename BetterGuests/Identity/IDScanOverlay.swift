import BetterGuestsUI
import SwiftUI

struct IDScanOverlay: View {
    let side: IDSide
    let isLocked: Bool
    let isCaptured: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasEntered = false
    @State private var isSweeping = false

    var body: some View {
        GeometryReader { proxy in
            let guide = IDFraming.guide(in: proxy.size, side: side)
            let corner = side == .selfie ? guide.width / 2 : 14
            let outline = RoundedRectangle(cornerRadius: corner, style: .continuous)
            ZStack {
                IDScanScrim(window: guide, corner: corner)
                    .fill(Color.black.opacity(0.45), style: FillStyle(eoFill: true))
                    .scaleEffect(lockScale)
                    .animation(BGMotion.sheet, value: isLocked)
                ZStack {
                    if !isLocked, !reduceMotion { sweep(over: guide.size).clipShape(outline) }
                    outline
                        .fill(BGColor.verified.opacity(0.16))
                        .overlay {
                            IDScanGrid()
                                .stroke(BGColor.verified.opacity(0.55), lineWidth: 1)
                                .clipShape(outline)
                        }
                        .opacity(isCaptured ? 1 : 0)
                        .animation(BGMotion.card, value: isCaptured)
                    outline.stroke(Color.white.opacity(0.35), lineWidth: 1)
                    if isLocked {
                        outline.stroke(BGColor.verified, lineWidth: 5)
                    } else if side == .selfie {
                        outline.stroke(Color.white, lineWidth: 3)
                    } else {
                        IDScanBrackets(corner: corner)
                            .stroke(Color.white, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    }
                }
                .frame(width: guide.width, height: guide.height)
                .scaleEffect(lockScale)
                .animation(BGMotion.sheet, value: isLocked)
                .position(x: guide.midX, y: guide.midY)
            }
            .scaleEffect(hasEntered || reduceMotion ? 1 : 1.08)
            .opacity(hasEntered ? 1 : 0)
        }
        .onAppear {
            withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.48)) { hasEntered = true }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { isSweeping = true }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var lockScale: CGFloat {
        isLocked && !reduceMotion ? 0.97 : 1
    }

    private func sweep(over size: CGSize) -> some View {
        let band = size.height * 0.18
        let travel = (size.height - band) / 2
        return LinearGradient(
            colors: [BGColor.verified.opacity(0), BGColor.verified.opacity(0.45), BGColor.verified.opacity(0)],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(width: size.width, height: band)
        .offset(y: isSweeping ? travel : -travel)
        .frame(width: size.width, height: size.height)
    }
}

private struct IDScanScrim: Shape {
    let window: CGRect
    let corner: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path(rect.insetBy(dx: -rect.width, dy: -rect.height))
        path.addRoundedRect(in: window, cornerSize: CGSize(width: corner, height: corner), style: .continuous)
        return path
    }
}

private struct IDScanGrid: Shape {
    private static let columns = 8

    func path(in rect: CGRect) -> Path {
        let cell = rect.width / CGFloat(Self.columns)
        let rows = max(Int((rect.height / cell).rounded()), 1)
        var path = Path()
        for column in 1..<Self.columns {
            let x = rect.minX + CGFloat(column) * cell
            path.move(to: CGPoint(x: x, y: rect.minY))
            path.addLine(to: CGPoint(x: x, y: rect.maxY))
        }
        for row in 1..<rows {
            let y = rect.minY + CGFloat(row) * rect.height / CGFloat(rows)
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return path
    }
}

private struct IDScanBrackets: Shape {
    let corner: CGFloat

    func path(in rect: CGRect) -> Path {
        let arm = rect.height * 0.18
        let corners: [(CGPoint, CGFloat, CGFloat)] = [
            (CGPoint(x: rect.minX, y: rect.minY), 1, 1),
            (CGPoint(x: rect.maxX, y: rect.minY), -1, 1),
            (CGPoint(x: rect.minX, y: rect.maxY), 1, -1),
            (CGPoint(x: rect.maxX, y: rect.maxY), -1, -1),
        ]
        var path = Path()
        for (point, right, down) in corners {
            path.move(to: CGPoint(x: point.x, y: point.y + down * (corner + arm)))
            path.addLine(to: CGPoint(x: point.x, y: point.y + down * corner))
            path.addQuadCurve(to: CGPoint(x: point.x + right * corner, y: point.y), control: point)
            path.addLine(to: CGPoint(x: point.x + right * (corner + arm), y: point.y))
        }
        return path
    }
}

struct IDScanHint: View {
    let text: String

    var body: some View {
        Text(text)
            .font(BGFont.sans(15, weight: .medium))
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
            .id(text)
            .transition(.opacity)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background {
                Capsule()
                    .fill(.ultraThinMaterial)
                    .overlay { Capsule().fill(Color.black.opacity(0.3)) }
                    .environment(\.colorScheme, .dark)
            }
            .animation(BGMotion.card, value: text)
            .padding(.horizontal, 16)
    }
}

struct IDTakenPhoto: View {
    let image: UIImage
    let label: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasSettled = false

    var body: some View {
        Color.black
            .overlay {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(hasSettled || reduceMotion ? 1 : 1.08)
                    .accessibilityLabel(Text(label))
            }
            .overlay {
                Color.white.opacity(hasSettled ? 0 : 1).accessibilityHidden(true)
            }
            .onAppear {
                withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.48)) { hasSettled = true }
            }
    }
}
