import BetterGuestsUI
import SwiftUI

/// Age gate (web: /confirm-age). Server: POST /compliance/age.
struct AgeConfirmSheet: View {
    let api: MemberAPI
    let onConfirmed: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var birthday = Calendar.current.date(byAdding: .year, value: -30, to: .now) ?? .now
    @State private var isSaving = false
    @State private var problem: String?
    @State private var blocked = false

    var body: some View {
        VStack(alignment: .leading, spacing: BGSpace.card) {
            HStack {
                Spacer()
                BGCloseButton { dismiss() }
            }
            Text("Confirm your age")
                .font(BGFont.sans(26, weight: .semibold, relativeTo: .title))
                .tracking(-0.5)
                .accessibilityAddTraits(.isHeader)
            Text("You must be 18 or older to book, host or verify your ID. We only keep your age confirmation, not a copy of your birthday.")
                .font(BGFont.sans(16))
                .foregroundStyle(BGColor.ink2)
            DatePicker(
                "Date of birth",
                selection: $birthday,
                in: ...Date.now,
                displayedComponents: .date
            )
            .datePickerStyle(.wheel)
            .labelsHidden()
            .frame(maxWidth: .infinity)
            if blocked {
                BGBanner(.error, message: "You must be 18 or older to use this part of Better Guests.")
            } else if let problem {
                BGBanner(.error, message: problem)
            }
            BGButton(LocalizedStringKey(isSaving ? "Saving…" : "Confirm"), variant: .accent, size: .md) {
                Task { await save() }
            }
            .disabled(isSaving || blocked)
            Spacer(minLength: 0)
        }
        .foregroundStyle(BGColor.ink)
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .background(BGColor.card)
        .presentationBackground(BGColor.card)
        .presentationCornerRadius(BGRadius.sheet)
        .interactiveDismissDisabled(isSaving)
    }

    private func save() async {
        problem = nil
        guard Compliance.isAdult(born: birthday) else {
            blocked = true
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            try await api.confirmAge(dateOfBirth: birthday)
            onConfirmed()
            dismiss()
        } catch let error as APIError where error.code == Compliance.underageCode {
            blocked = true
        } catch {
            problem = APIError.reason(for: error)
        }
    }
}

/// Biometric consent step shown before ID verification. Server: POST /compliance/consents.
struct BiometricConsentSheet: View {
    let api: MemberAPI
    let onGranted: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var isSaving = false
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: BGSpace.card) {
            HStack {
                Spacer()
                BGCloseButton { dismiss() }
            }
            Text("Face match consent")
                .font(BGFont.sans(26, weight: .semibold, relativeTo: .title))
                .tracking(-0.5)
                .accessibilityAddTraits(.isHeader)
            Text("To verify your ID we compare a selfie with your photo ID. We use this only to check it is you, and you can delete your ID data any time by deleting your account.")
                .font(BGFont.sans(16))
                .foregroundStyle(BGColor.ink2)
            if let problem { BGBanner(.error, message: problem) }
            BGButton(LocalizedStringKey(isSaving ? "Saving…" : "I agree"), variant: .accent, size: .md) {
                Task { await grant() }
            }
            .disabled(isSaving)
            BGButton("Not now", variant: .deny, size: .md) { dismiss() }
            Spacer(minLength: 0)
        }
        .foregroundStyle(BGColor.ink)
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .background(BGColor.card)
        .presentationBackground(BGColor.card)
        .presentationCornerRadius(BGRadius.sheet)
    }

    private func grant() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await api.grantBiometricConsent()
            onGranted()
            dismiss()
        } catch {
            problem = APIError.reason(for: error)
        }
    }
}
