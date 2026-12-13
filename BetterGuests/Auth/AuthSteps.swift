import BetterGuestsUI
import SwiftUI

private struct AuthLead: View {
    let text: Text

    var body: some View {
        text
            .font(BGFont.sans(15))
            .foregroundStyle(BGColor.ink2)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private func emphasized(_ value: String) -> Text {
    Text(value)
        .font(BGFont.sans(15, weight: .medium))
        .foregroundColor(BGColor.ink)
}

struct WelcomeStep: View {
    let model: AuthModel

    var body: some View {
        if let remembered = model.remembered {
            VStack(alignment: .leading, spacing: BGSpace.control) {
                VStack(alignment: .leading, spacing: 8) {
                    BGAvatar(name: remembered.firstName, url: remembered.avatarURL, size: .lg)
                    if !remembered.firstName.isEmpty {
                        Text(remembered.firstName)
                            .font(BGFont.sans(32, weight: .medium, relativeTo: .title))
                            .tracking(-1.9)
                    }
                    AuthLead(text: emphasized(remembered.maskedEmail))
                }
                BGButton("Log in", isLoading: model.busy == .identify, fullWidth: true) {
                    Task { await model.continueRemembered() }
                }
                .disabled(!model.isReady)
                BGButton("Not you?", variant: .ghost, size: .md, fullWidth: true) {
                    model.forgetRemembered()
                }
            }
        }
    }
}

struct ChooseStep: View {
    @Bindable var model: AuthModel
    @FocusState private var isEditingEmail: Bool

    var body: some View {
        VStack(spacing: BGSpace.control) {
            BGTextField(
                "Email",
                text: $model.email,
                helper: "We email you a code to sign in. No password needed.",
                error: model.emailError.map { LocalizedStringKey($0) }
            )
                .focused($isEditingEmail)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.continue)
                .onSubmit { Task { await model.submitEmail() } }
                .onChange(of: isEditingEmail) {
                    if !isEditingEmail { model.validateEmailAfterEditing() }
                }
                .disabled(model.isWorking)

            BGButton("Send code", isLoading: model.busy == .identify || !model.isReady, fullWidth: true) {
                Task { await model.submitEmail() }
            }
            .disabled(model.validEmail == nil || (model.isWorking && model.busy != .identify))

            BGDivider("or")

            social(.apple)
            social(.google)
            social(.facebook)

            legalNotice
        }
    }

    private var legalNotice: some View {
        let terms = SitePage.terms.url?.absoluteString ?? ""
        let privacy = SitePage.privacy.url?.absoluteString ?? ""
        return Text("By continuing, you agree to our [Terms](\(terms)) and [Privacy Policy](\(privacy)).")
            .font(BGFont.sans(13))
            .foregroundStyle(BGColor.ink2)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }

    private func social(_ provider: BGProvider) -> some View {
        let isOwnTask = model.busy == .provider(provider)
        return BGSocialButton(provider, isLoading: isOwnTask) {
            Task { await model.signIn(with: provider) }
        }
        .disabled(!model.isReady || (model.isWorking && !isOwnTask))
    }
}

struct CodeStep: View {
    @Bindable var model: AuthModel

    var body: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            AuthLead(
                text: Text("Code sent to ") + emphasized(model.sentTo)
                    + Text(". Expires in \(AuthModel.codeLifetimeMinutes) minutes.")
            )

            BGOtpInput(code: $model.code, length: AuthModel.codeLength, error: model.codeError) { entered in
                Task { await model.verify(entered) }
            }
            .disabled(model.isWorking)

            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                actions(secondsLeft: model.secondsUntilResend(at: timeline.date))
            }

            if model.busy == .verify {
                AuthLead(text: Text("Checking code…"))
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func actions(secondsLeft: Int) -> some View {
        HStack {
            BGButton("Back", variant: .ghost, size: .md) { model.back() }
                .disabled(model.isWorking)
            Spacer()
            BGButton(
                secondsLeft > 0 ? "Resend code in \(secondsLeft)s" : "Resend code",
                variant: .ghost,
                size: .md,
                isLoading: model.busy == .resend
            ) {
                Task { await model.resend() }
            }
            .disabled(secondsLeft > 0 || (model.isWorking && model.busy != .resend))
        }
    }
}

struct NameStep: View {
    @Bindable var model: AuthModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            BGTextField("First name", text: $model.firstName)
                .textContentType(.givenName)
            BGTextField("Last name", text: $model.lastName)
                .textContentType(.familyName)
            BGButton("Create account", isLoading: model.busy == .saveName, fullWidth: true) {
                Task { await model.saveName() }
            }
        }
    }
}
