import BetterGuestsUI
import SwiftUI

struct ProfileCard: View {
    let user: SessionUser
    let isVerified: Bool
    let stats: [ProfileStat]
    let changePhoto: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: BGSpace.control) {
            identity.frame(maxWidth: .infinity)
            figures.frame(width: 128, alignment: .leading)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
        .background {
            RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous)
                .fill(BGColor.card)
                .shadow(color: .black.opacity(0.10), radius: 18, y: 8)
                .shadow(color: .black.opacity(0.04), radius: 2, y: 1)
        }
    }

    private var identity: some View {
        VStack(spacing: 4) {
            Button(action: changePhoto) {
                BGAvatar(name: user.name, url: user.avatarURL, size: .lg)
                    .scaleEffect(1.25)
                    .frame(width: 120, height: 120)
                    .overlay(alignment: .bottomTrailing) {
                        if isVerified { badge }
                    }
            }
            .buttonStyle(BGPressStyle())
            .accessibilityLabel(Text(isVerified ? "Change your photo, ID verified" : "Change your photo"))
            .padding(.bottom, 8)
            Text(user.shortName)
                .font(BGFont.sans(30, weight: .semibold, relativeTo: .title))
                .tracking(-0.9)
                .foregroundStyle(BGColor.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            if !user.lives.isEmpty {
                Text(user.lives)
                    .font(BGFont.sans(14))
                    .foregroundStyle(BGColor.ink2)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var badge: some View {
        Image(systemName: "checkmark.shield.fill")
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 38, height: 38)
            .background(BGColor.bubbleSent, in: Circle())
            .overlay { Circle().strokeBorder(BGColor.card, lineWidth: 3) }
            .accessibilityHidden(true)
    }

    private var figures: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(stats) { stat in
                if stat.id != stats.first?.id {
                    BGDivider()
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(stat.value)
                        .font(BGFont.sans(24, weight: .semibold, relativeTo: .title2))
                        .monospacedDigit()
                    Text(stat.label)
                        .font(BGFont.sans(12, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(BGColor.ink)
                .accessibilityElement(children: .combine)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}
