import BetterGuestsUI
import SwiftUI
import UIKit

enum ProfileTabIcon {
    private static let photoDiameter: CGFloat = 25
    private static let ringGap: CGFloat = 2
    private static let ringWidth: CGFloat = 1.5

    static func load(_ url: URL?) async -> UIImage? {
        guard let url, let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        return UIImage(data: data)
    }

    static func image(photo: UIImage, selected: Bool, scheme: ColorScheme) -> UIImage {
        let side = photoDiameter + 2 * (ringGap + ringWidth)
        let bounds = CGRect(x: 0, y: 0, width: side, height: side)
        let circle = bounds.insetBy(dx: ringGap + ringWidth, dy: ringGap + ringWidth)
        let traits = UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)

        return UIGraphicsImageRenderer(size: bounds.size).image { _ in
            if selected {
                let ring = UIBezierPath(ovalIn: bounds.insetBy(dx: ringWidth / 2, dy: ringWidth / 2))
                ring.lineWidth = ringWidth
                UIColor(BGColor.ink).resolvedColor(with: traits).setStroke()
                ring.stroke()
            }
            UIBezierPath(ovalIn: circle).addClip()
            photo.draw(in: aspectFill(photo.size, in: circle))
        }
        .withRenderingMode(.alwaysOriginal)
    }

    private static func aspectFill(_ size: CGSize, in target: CGRect) -> CGRect {
        let scale = max(target.width / size.width, target.height / size.height)
        let filled = CGSize(width: size.width * scale, height: size.height * scale)
        return CGRect(
            x: target.midX - filled.width / 2,
            y: target.midY - filled.height / 2,
            width: filled.width,
            height: filled.height
        )
    }
}
