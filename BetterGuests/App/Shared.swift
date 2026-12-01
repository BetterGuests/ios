import BetterGuestsUI
import SwiftUI
import UIKit

extension UIImage {
    static func bundled(_ name: String) -> UIImage {
        guard let url = Bundle.main.url(forResource: name, withExtension: nil),
              let image = UIImage(contentsOfFile: url.path) else { return UIImage() }
        return image
    }
}

extension Image {
    static var destructiveTrash: Image {
        let symbol = UIImage(systemName: "trash") ?? UIImage()
        return Image(uiImage: symbol.withTintColor(.systemRed, renderingMode: .alwaysOriginal))
    }
}
