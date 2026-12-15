import BetterGuestsUI
import ClerkKit
import SwiftUI

struct AccountBasicsSheet: View {
    let api: MemberAPI
    let onDone: () -> Void

    private enum Busy { case idle, send, verify, agree }

    @Environment(\.dismiss) private var dismiss
    @State private var status: TrustStatus?
    @State private var loadFailed = false
    @State private var busy = Busy.idle
    @State private var problem: String?
    @State private var typed = ""
    @State private var code = ""
    @State private var pending: PhoneNumber?
    @State private var agreed = false

    var body: some View {
        VStack(alignment: .leading, spacing: BGSpace.card) {
            HStack {
                Spacer()
                BGCloseButton { dismiss() }
            }
            Text("Finish your account")
                .font(BGFont.sans(26, weight: .semibold, relativeTo: .title))
                .tracking(-0.5)
                .accessibilityAddTraits(.isHeader)
            content
            Spacer(minLength: 0)
        }
        .foregroundStyle(BGColor.ink)
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .background(BGColor.card)
        .presentationBackground(BGColor.card)
        .presentationCornerRadius(BGRadius.sheet)
        .interactiveDismissDisabled(busy != .idle)
        .task { await load() }
    }

    @ViewBuilder
    private var content: some View {
        if loadFailed {
            BGBanner(.error, message: "We couldn’t load your account. Close this and try again.")
        } else if let status, !status.isComplete {
            Text("Step \(status.phoneVerified ? 2 : 1) of 2")
                .font(BGFont.sans(15))
                .foregroundStyle(BGColor.ink2)
            if let problem { BGBanner(.error, message: problem) }
            if status.phoneVerified {
                agreementStep(status)
            } else {
                phoneStep
            }
        } else {
            BGBrandLoader("Loading your verification")
                .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var phoneStep: some View {
        Text("Your mobile number")
            .font(BGFont.sans(18, weight: .semibold))
            .accessibilityAddTraits(.isHeader)
        if let pending {
            Text("Code sent to \(pending.phoneNumber)")
                .font(BGFont.sans(15))
                .foregroundStyle(BGColor.ink2)
            BGOtpInput(code: $code) { entered in
                Task { await verify(entered) }
            }
            .disabled(busy != .idle)
            BGButton("Use a different number", variant: .ghost, size: .md) {
                self.pending = nil
                code = ""
            }
            .disabled(busy != .idle)
        } else {
            BGTextField("Mobile number", text: $typed)
                .keyboardType(.phonePad)
                .textContentType(.telephoneNumber)
                .disabled(busy != .idle)
            Text("We’ll text a one-time code to confirm it’s yours. Message and data rates may apply. We don’t send marketing texts, and we keep only a scrambled form of your number to spot repeat accounts.")
                .font(BGFont.sans(13))
                .foregroundStyle(BGColor.ink2)
                .fixedSize(horizontal: false, vertical: true)
            BGButton("Text me a code", size: .md, isLoading: busy == .send, fullWidth: true) {
                Task { await sendCode() }
            }
            .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty || busy != .idle)
        }
    }

    @ViewBuilder
    private func agreementStep(_ status: TrustStatus) -> some View {
        Text("The guest agreement")
            .font(BGFont.sans(18, weight: .semibold))
            .accessibilityAddTraits(.isHeader)
        if status.currentAgreementVersion != Trust.agreementVersion {
            BGBanner(.error, message: "There’s a newer guest agreement. Accept it on better-guests.com, or update the app.")
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text(Trust.agreementTitle).font(BGFont.sans(16, weight: .semibold))
                    ForEach(Trust.agreementSections) { section in
                        Text(section.heading)
                            .font(BGFont.sans(14, weight: .semibold))
                            .padding(.top, 4)
                        Text(section.body)
                            .font(BGFont.sans(14))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("Version \(Trust.agreementVersion). This adds to our terms and privacy policy.")
                        .font(BGFont.sans(13))
                        .foregroundStyle(BGColor.ink2)
                        .padding(.top, 4)
                }
                .padding(16)
            }
            .frame(maxHeight: 320)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(BGColor.hairline))
            BGCheckbox(isChecked: $agreed) {
                Text("I have read and agree to the BetterGuests guest agreement.")
                    .font(BGFont.sans(15))
            }
            .disabled(busy != .idle)
            BGButton("Agree and continue", size: .md, isLoading: busy == .agree, fullWidth: true) {
                Task { await agree() }
            }
            .disabled(!agreed || busy != .idle)
        }
    }

    private func load() async {
        do {
            let loaded = try await api.trustStatus()
            if !loaded.phoneVerified, hasVerifiedClerkPhone {
                finish(with: try await api.syncVerifiedPhone())
            } else {
                finish(with: loaded)
            }
        } catch is CancellationError {
        } catch {
            loadFailed = true
        }
    }

    private var hasVerifiedClerkPhone: Bool {
        guard ClerkSetup.isEnabled, let account = Clerk.shared.user else { return false }
        return account.phoneNumbers.contains { $0.verification?.status == .verified }
    }

    private func sendCode() async {
        problem = nil
        guard let number = Trust.e164(typed) else {
            problem = "Enter a mobile number, like 618 555 0100."
            return
        }
        guard ClerkSetup.isEnabled, let account = Clerk.shared.user else {
            problem = "Sign in again, then add your number."
            return
        }
        busy = .send
        defer { busy = .idle }
        do {
            let existing = account.phoneNumbers.first { $0.phoneNumber == number }
            if existing?.verification?.status == .verified {
                finish(with: try await api.syncVerifiedPhone())
                return
            }
            let phone: PhoneNumber
            if let existing {
                phone = existing
            } else {
                phone = try await account.createPhoneNumber(number)
            }
            pending = try await phone.sendCode()
        } catch let error as APIError {
            problem = APIError.reason(for: error)
        } catch {
            problem = AuthCopy.describe(error)
        }
    }

    private func verify(_ entered: String) async {
        guard let pending, busy == .idle else { return }
        problem = nil
        busy = .verify
        defer { busy = .idle }
        do {
            let checked = try await pending.verifyCode(entered)
            guard checked.verification?.status == .verified else {
                problem = "That code didn’t work. Check it and try again."
                code = ""
                return
            }
            _ = try? await Clerk.shared.user?.reload()
            self.pending = nil
            finish(with: try await api.syncVerifiedPhone())
        } catch let error as APIError {
            problem = APIError.reason(for: error)
        } catch {
            problem = AuthCopy.describe(error)
            code = ""
        }
    }

    private func agree() async {
        problem = nil
        busy = .agree
        defer { busy = .idle }
        do {
            finish(with: try await api.acceptAgreement())
        } catch {
            problem = "We could not save that. Close this and try again."
        }
    }

    private func finish(with loaded: TrustStatus) {
        status = loaded
        guard loaded.isComplete else { return }
        onDone()
        dismiss()
    }
}
