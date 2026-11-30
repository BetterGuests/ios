import BetterGuestsUI
import SwiftUI

struct EmptyPanel: View {
    let image: String
    let title: String
    let message: String
    var actionLabel: String?
    var action: () -> Void = {}

    var body: some View {
        VStack(spacing: 10) {
            Image(uiImage: .bundled(image))
                .resizable()
                .scaledToFit()
                .frame(width: 160, height: 160)
                .accessibilityHidden(true)
            Text(title)
                .font(BGFont.sans(19, weight: .medium))
                .foregroundStyle(BGColor.ink)
            Text(message)
                .font(BGFont.sans(15))
                .foregroundStyle(BGColor.ink2)
            if let actionLabel {
                BGButton(LocalizedStringKey(actionLabel), variant: .secondary, size: .md, action: action)
                    .padding(.top, 6)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, BGSpace.card)
    }
}

struct SignInGate: View {
    let image: String
    let title: String
    let message: String

    @State private var explains = false
    @Environment(SessionStore.self) private var session

    var body: some View {
        VStack(spacing: BGSpace.control) {
            Spacer()
            EmptyPanel(image: image, title: title, message: message, actionLabel: "Log in or sign up") {
                if ClerkSetup.isEnabled {
                    session.requestSignIn()
                } else {
                    explains = true
                }
            }
            #if DEBUG
            if APIClient.configured.usesFixtures {
                BGButton("Use sample account (debug)", variant: .ghost, size: .sm) {
                    session.useSampleAccount(client: .configured)
                }
            }
            #endif
            Spacer()
        }
        .signInNotice(isPresented: $explains)
    }
}

struct PageHeading: View {
    let title: String

    var body: some View {
        Text(title)
            .font(BGFont.sans(24, weight: .semibold, relativeTo: .title2))
            .tracking(-0.5)
            .foregroundStyle(BGColor.ink)
            .accessibilityAddTraits(.isHeader)
    }
}

extension View {
    func stubNotice(_ message: Binding<String?>) -> some View {
        alert(
            "Not in the app yet",
            isPresented: Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }

    func solidStatusBar() -> some View {
        overlay(alignment: .top) {
            Color.clear
                .frame(height: 0)
                .background(BGColor.ground.ignoresSafeArea(edges: .top))
                .accessibilityHidden(true)
        }
    }

    func liftedCard(radius: CGFloat = 22) -> some View {
        background(BGColor.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .shadow(color: .black.opacity(0.06), radius: 3, y: 2)
            .shadow(color: .black.opacity(0.1), radius: 16, y: 12)
    }
}

struct CoverThumb: View {
    let url: URL?
    let side: CGFloat
    var radius: CGFloat = 14

    var body: some View {
        BGColor.sunken
            .overlay {
                if let url {
                    AsyncImage(url: url) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        BGColor.sunken
                    }
                }
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .accessibilityHidden(true)
    }
}
