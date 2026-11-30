import SwiftUI

@main
struct BetterGuestsApp: App {
    init() {
        ClerkSetup.configure()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
