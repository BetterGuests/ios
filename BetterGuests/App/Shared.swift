import BetterGuestsUI
import SwiftUI
import UIKit

struct StateMessage: View {
    let title: String
    let message: String
    let actionLabel: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Text(title)
                .font(BGFont.sans(19, weight: .medium))
                .foregroundStyle(BGColor.ink)
            Text(message)
                .font(BGFont.sans(15))
                .foregroundStyle(BGColor.ink2)
            BGButton(LocalizedStringKey(actionLabel), variant: .secondary, size: .md, action: action)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, BGSpace.group)
    }
}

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
