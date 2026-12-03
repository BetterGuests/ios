import BetterGuestsUI
import SwiftUI

struct GuestTierTag: View {
    let text: String

    var body: some View {
        Text(text)
            .font(BGFont.sans(12, weight: .medium))
            .foregroundStyle(BGColor.ink2)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(BGColor.sunken, in: Capsule())
            .accessibilityLabel(Text(text))
    }
}
