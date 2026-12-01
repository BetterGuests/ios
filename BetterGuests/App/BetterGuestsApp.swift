import UIKit
import BetterGuestsUI
import SwiftUI

@main
struct BetterGuestsApp: App {
    init() {
        ClerkSetup.configure()
        TabBarType.apply()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .background(TextSizeLimit())
        }
    }
}

private struct TextSizeLimit: UIViewRepresentable {
    func makeUIView(context: Context) -> TextSizeLimitView { TextSizeLimitView() }

    func updateUIView(_ view: TextSizeLimitView, context: Context) {}
}

private final class TextSizeLimitView: UIView {
    private static let largest = UIContentSizeCategory.accessibilityMedium

    override init(frame: CGRect) {
        super.init(frame: frame)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applyLimit),
            name: UIContentSizeCategory.didChangeNotification,
            object: nil
        )
    }

    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        applyLimit()
    }

    @objc private func applyLimit() {
        guard let scene = window?.windowScene else { return }
        let chosen = UIApplication.shared.preferredContentSizeCategory
        scene.traitOverrides.preferredContentSizeCategory = min(chosen, Self.largest)
    }
}

@MainActor
private enum TabBarType {
    private static let size: CGFloat = 10

    static func apply() {
        _ = BGFont.sans(size)
        guard let font = UIFont(name: "Geist-Medium", size: size) else { return }
        for state in [UIControl.State.normal, .selected] {
            UITabBarItem.appearance().setTitleTextAttributes([.font: font], for: state)
        }
    }
}
