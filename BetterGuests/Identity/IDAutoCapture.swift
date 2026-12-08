import CoreGraphics

struct IDAutoCapture {
    enum Sighting: Equatable {
        case searching, moving, steady
    }

    private static let cardFramesNeeded = 6
    private static let selfieFramesNeeded = 15
    private static let selfieCountdown = 3
    private static let minimumCardWidth: CGFloat = 0.64
    private static let maximumCardWidth: CGFloat = 1.15
    private static let minimumFaceWidth: CGFloat = 0.3
    private static let maximumFaceWidth: CGFloat = 1.15
    private static let maximumDrift: CGFloat = 0.06

    let side: IDSide
    private(set) var sighting = Sighting.searching
    private var previous: CGRect?
    private var steadyFrames = 0

    init(side: IDSide) {
        self.side = side
    }

    private var framesNeeded: Int {
        side == .selfie ? Self.selfieFramesNeeded : Self.cardFramesNeeded
    }

    mutating func see(_ subject: CGRect?, guide: CGRect) -> Bool {
        guard let subject, fills(subject, guide: guide) else {
            reset()
            return false
        }
        let held = previous.map { drift(from: $0, to: subject, guide: guide) <= Self.maximumDrift } ?? false
        previous = subject
        sighting = held ? .steady : .moving
        steadyFrames = held ? steadyFrames + 1 : max(0, steadyFrames - 1)
        guard steadyFrames >= framesNeeded else { return false }
        reset()
        return true
    }

    mutating func reset() {
        sighting = .searching
        previous = nil
        steadyFrames = 0
    }

    var hint: String {
        switch sighting {
        case .searching:
            return side == .selfie ? "Fit your face inside the outline" : "Fit your ID inside the frame"
        case .moving:
            return side == .selfie ? "Look at the camera and hold still" : "Hold still"
        case .steady:
            guard side == .selfie else { return "Hold still" }
            let framesPerCount = framesNeeded / Self.selfieCountdown
            return "Hold still… \(max(1, Self.selfieCountdown - steadyFrames / framesPerCount))"
        }
    }

    private func fills(_ subject: CGRect, guide: CGRect) -> Bool {
        guard guide.width > 0, guide.contains(CGPoint(x: subject.midX, y: subject.midY)) else { return false }
        let share = subject.width / guide.width
        if side == .selfie { return share >= Self.minimumFaceWidth && share <= Self.maximumFaceWidth }
        return share >= Self.minimumCardWidth && share <= Self.maximumCardWidth
    }

    private func drift(from old: CGRect, to new: CGRect, guide: CGRect) -> CGFloat {
        max(abs(new.midX - old.midX), abs(new.midY - old.midY), abs(new.width - old.width)) / guide.width
    }
}

enum IDFraming {
    private static let widthShare: CGFloat = 0.92
    private static let heightShare: CGFloat = 0.86
    private static let cropMargin: CGFloat = 0.08

    static func aspect(for side: IDSide) -> CGFloat {
        switch side {
        case .selfie: 3 / 4
        case .passport: 125 / 88
        case .front, .back: 85.6 / 54
        }
    }

    static func guide(in stage: CGSize, side: IDSide) -> CGRect {
        let aspect = aspect(for: side)
        let width = min(stage.width * widthShare, stage.height * heightShare * aspect)
        let height = width / aspect
        return CGRect(x: (stage.width - width) / 2, y: (stage.height - height) / 2, width: width, height: height)
    }

    static func onStage(_ normalized: CGRect, picture: CGSize, stage: CGSize) -> CGRect {
        let scale = max(stage.width / max(picture.width, 1), stage.height / max(picture.height, 1))
        let shown = CGSize(width: picture.width * scale, height: picture.height * scale)
        return CGRect(
            x: normalized.minX * shown.width - (shown.width - stage.width) / 2,
            y: (1 - normalized.maxY) * shown.height - (shown.height - stage.height) / 2,
            width: normalized.width * shown.width,
            height: normalized.height * shown.height
        )
    }

    static func cropArea(around guide: CGRect) -> CGRect {
        guide.insetBy(dx: -guide.width * cropMargin, dy: -guide.height * cropMargin)
    }
}
