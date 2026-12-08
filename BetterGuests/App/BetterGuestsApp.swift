import UIKit
import BetterGuestsUI
import SwiftUI

@main
struct BetterGuestsApp: App {
    init() {
        ClerkSetup.configure()
        TabBarStyle.apply()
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
private enum TabBarStyle {
    private static let size: CGFloat = 10

    static func apply() {
        let appearance = UITabBarAppearance()
        let layouts = [
            appearance.stackedLayoutAppearance,
            appearance.inlineLayoutAppearance,
            appearance.compactInlineLayoutAppearance,
        ]
        _ = BGFont.sans(size)
        let font = UIFont(name: "Geist-Medium", size: size)
        for item in layouts.flatMap({ [$0.normal, $0.selected] }) {
            item.badgeBackgroundColor = UIColor(BGColor.bubbleSent)
            if let font { item.titleTextAttributes = [.font: font] }
        }
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }
}
