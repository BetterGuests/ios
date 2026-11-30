import BetterGuestsUI
import ClerkKit
import SwiftUI

struct AuthSheet: View {
    @State private var model = AuthModel()
    @State private var isSlow = false
    @Environment(\.dismiss) private var dismiss
    @Environment(SessionStore.self) private var session

    private static let slowLoadDelay = Duration.seconds(10)

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: BGSpace.control) {
                    if let notice {
                        BGBanner(.error, message: notice)
                    }
                    stepContent
                }
                .padding(.horizontal, 28)
                .padding(.top, BGSpace.card)
                .padding(.bottom, 32)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(BGColor.card)
        .foregroundStyle(BGColor.ink)
        .presentationBackground(BGColor.card)
        .presentationCornerRadius(BGRadius.sheet)
        .onChange(of: session.user, initial: true) { model.signedInUserChanged() }
        .onChange(of: model.isFinished) { if model.isFinished { dismiss() } }
        .task {
            try? await Task.sleep(for: Self.slowLoadDelay)
            isSlow = true
        }
    }

    private var notice: String? {
        model.problem ?? (isSlow && !model.isReady ? AuthCopy.slowLoad : nil)
    }

    private var header: some View {
        ZStack {
            Text(model.step.title)
                .font(BGFont.sans(16, weight: .medium))
                .tracking(-0.4)
                .lineLimit(1)
                .padding(.horizontal, 100)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 4) {
                BGCloseButton { dismiss() }
                if model.step == .code {
                    Button {
                        model.back()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .medium))
                            .frame(width: 44, height: 44)
                            .contentShape(Circle())
                    }
                    .buttonStyle(BGPressStyle())
                    .accessibilityLabel(Text("Back"))
                }
                Spacer()
            }
        }
        .padding(12)
    }

    @ViewBuilder
    private var stepContent: some View {
        switch model.step {
        case .welcome: WelcomeStep(model: model)
        case .choose: ChooseStep(model: model)
        case .code: CodeStep(model: model)
        case .name: NameStep(model: model)
        }
    }
}

extension View {
    func signInNotice(isPresented: Binding<Bool>) -> some View {
        modifier(SignInNotice(isPresented: isPresented))
    }
}

private struct SignInNotice: ViewModifier {
    @Binding var isPresented: Bool
    @State private var showsSheet = false
    @State private var showsAlert = false
    @Environment(SessionStore.self) private var session

    func body(content: Content) -> some View {
        content
            .onChange(of: isPresented) {
                guard isPresented else { return }
                if session.user == nil && ClerkSetup.isEnabled {
                    showsSheet = true
                } else {
                    showsAlert = true
                }
            }
            .sheet(isPresented: $showsSheet, onDismiss: { isPresented = false }) {
                AuthSheet().environment(session)
            }
            .alert(title, isPresented: $showsAlert) {
                Button("OK", role: .cancel) { isPresented = false }
            } message: {
                Text(message)
            }
    }

    private var title: String {
        session.user == nil ? "Sign in is not set up in this build" : "Not in the app yet"
    }

    private var message: String {
        session.user == nil
            ? "Saving, booking and messaging need an account. Use the website for now."
            : "Saving, booking and messaging are not connected yet. Use the website for now."
    }
}
