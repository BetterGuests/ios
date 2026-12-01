import BetterGuestsUI
import SwiftUI

/// In-app account deletion (App Store requirement). Server: GET /account/deletion, DELETE /account.
struct DeleteAccountSheet: View {
    let api: MemberAPI
    /// Called after the server confirms deletion; signs the user out locally.
    let onDeleted: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var preview: Loadable<DeletionPreview> = .loading
    @State private var confirming = false
    @State private var isDeleting = false
    @State private var problem: String?

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: BGSpace.card) {
                HStack {
                    Spacer()
                    BGCloseButton { dismiss() }.disabled(isDeleting)
                }
                Text("Delete account")
                    .font(BGFont.sans(26, weight: .semibold, relativeTo: .title))
                    .tracking(-0.5)
                    .accessibilityAddTraits(.isHeader)
                content
                if let problem { BGBanner(.error, message: problem) }
                Spacer(minLength: 0)
            }
            .foregroundStyle(BGColor.ink)
            .padding(.horizontal, 24)
            .padding(.top, 12)
            if confirming {
                ConfirmDelete(
                    title: "Delete your account?",
                    message: "This permanently removes your profile, messages and ID data. You cannot undo it.",
                    isBusy: isDeleting,
                    confirmLabel: "Delete account",
                    busyLabel: "Deleting…",
                    onCancel: { confirming = false },
                    onConfirm: { Task { await delete() } }
                )
            }
        }
        .background(BGColor.card)
        .presentationBackground(BGColor.card)
        .presentationCornerRadius(BGRadius.sheet)
        .interactiveDismissDisabled(isDeleting)
        .task { await load() }
    }

    @ViewBuilder
    private var content: some View {
        switch preview {
        case .loading:
            ProgressView().frame(maxWidth: .infinity).padding(.top, 24)
        case .failed:
            BGBanner(.error, message: "We couldn’t check your account.")
            BGButton("Try again", variant: .secondary, size: .md) { Task { await load() } }
        case .ready(let preview):
            if preview.allowed {
                Text(summary(preview))
                    .font(BGFont.sans(16))
                    .foregroundStyle(BGColor.ink2)
                BGButton("Delete my account", variant: .danger, size: .md) { confirming = true }
            } else {
                Text("You can’t delete your account yet. Sort these out first:")
                    .font(BGFont.sans(16))
                    .foregroundStyle(BGColor.ink2)
                ForEach(preview.blockers) { blocker in
                    Text(blocker.explanation).font(BGFont.sans(15))
                }
            }
        }
    }

    private func summary(_ preview: DeletionPreview) -> String {
        var parts = ["Deleting your account is permanent."]
        if preview.hostedStaysToCancel > 0 {
            parts.append("\(preview.hostedStaysToCancel) upcoming stay(s) you host will be cancelled and refunded.")
        }
        if preview.tripsAhead > 0 {
            parts.append("\(preview.tripsAhead) upcoming trip(s) will be cancelled.")
        }
        return parts.joined(separator: " ")
    }

    private func load() async {
        preview = .loading
        do { preview = .ready(try await api.deletionPreview()) } catch { preview = .failed }
    }

    private func delete() async {
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await api.deleteAccount()
            confirming = false
            dismiss()
            onDeleted()
        } catch let error as APIError where error.code == "account_deletion_blocked" {
            confirming = false
            await load()
        } catch {
            confirming = false
            problem = APIError.reason(for: error)
        }
    }
}
