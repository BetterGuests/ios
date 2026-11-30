import BetterGuestsUI
import SwiftUI

struct EditProfileSheet: View {
    let user: SessionUser
    let save: (ProfileEdit) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: ProfileEdit
    @State private var isSaving = false
    @State private var problem: String?
    @State private var stub: String?
    @FocusState private var focused: String?

    init(user: SessionUser, save: @escaping (ProfileEdit) async throws -> Void) {
        self.user = user
        self.save = save
        _draft = State(initialValue: ProfileEdit(user))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            BGDivider()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    photo
                    Text("My profile")
                        .font(BGFont.sans(24, weight: .semibold, relativeTo: .title2))
                        .tracking(-0.7)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.bottom, 8)
                    Text("Hosts and guests can see your profile, so they know who is coming.")
                        .font(BGFont.sans(15))
                        .foregroundStyle(BGColor.ink2)
                        .padding(.bottom, 12)
                    field("person", "First name", text: $draft.firstName, content: .givenName)
                    field("person.text.rectangle", "Last name", text: $draft.lastName, content: .familyName)
                    field("text.quote", "About you", text: $draft.bio, limit: ProfileEdit.bioLimit, isLong: true)
                    field("briefcase", "My work", text: $draft.work, limit: ProfileEdit.detailLimit, content: .jobTitle)
                    field("mappin.and.ellipse", "Where I live", text: $draft.lives, limit: ProfileEdit.detailLimit, content: .addressCityAndState)
                }
                .foregroundStyle(BGColor.ink)
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if focused == nil { footer }
        }
        .background(BGColor.ground)
        .stubNotice($stub)
        .interactiveDismissDisabled(isSaving)
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(BGRadius.sheet)
    }

    private var header: some View {
        Text("Edit profile")
            .font(BGFont.sans(17, weight: .semibold))
            .foregroundStyle(BGColor.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 76)
            .overlay(alignment: .trailing) {
                BGCloseButton { dismiss() }
                    .disabled(isSaving)
                    .padding(.trailing, 16)
            }
    }

    private var photo: some View {
        BGAvatar(name: user.name, url: user.avatarURL, size: .lg)
            .scaleEffect(1.75)
            .frame(width: 168, height: 168)
            .overlay(alignment: .bottom) {
                Button {
                    stub = "Changing your photo is not in the app yet."
                } label: {
                    Label("Edit", systemImage: "camera.fill")
                        .font(BGFont.sans(15, weight: .medium))
                        .foregroundStyle(BGColor.ink)
                        .padding(.horizontal, 20)
                        .frame(height: 44)
                        .background(BGColor.card, in: Capsule())
                        .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
                }
                .buttonStyle(BGPressStyle())
                .accessibilityLabel(Text("Edit photo"))
                .offset(y: 16)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 28)
            .padding(.bottom, 48)
    }

    private func field(
        _ symbol: String,
        _ label: String,
        text: Binding<String>,
        limit: Int? = nil,
        isLong: Bool = false,
        content: UITextContentType? = nil
    ) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: BGSpace.control) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .light))
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(label)
                        Spacer()
                        if isLong, let limit {
                            Text("\(text.wrappedValue.count)/\(limit)").monospacedDigit()
                        }
                    }
                    .font(BGFont.sans(12))
                    .foregroundStyle(BGColor.ink3)
                    .accessibilityHidden(true)
                    TextField("Add", text: text, axis: isLong ? .vertical : .horizontal)
                        .font(BGFont.sans(16))
                        .textContentType(content)
                        .lineLimit(isLong ? 6 : 1)
                        .accessibilityLabel(Text(label))
                        .focused($focused, equals: label)
                        .submitLabel(.done)
                        .onChange(of: text.wrappedValue) { _, value in
                            if let limit, value.count > limit { text.wrappedValue = String(value.prefix(limit)) }
                        }
                }
            }
            .padding(.vertical, 16)
            .frame(minHeight: 72)
            BGDivider()
        }
    }

    private var footer: some View {
        VStack(spacing: 12) {
            BGDivider()
            VStack(spacing: 12) {
                if let problem {
                    BGBanner(.error, message: problem)
                }
                BGButton("Done", variant: .dark, isLoading: isSaving, fullWidth: true, action: submit)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
        }
        .background(BGColor.ground)
    }

    private func submit() {
        guard draft.cleaned != ProfileEdit(user) else {
            dismiss()
            return
        }
        guard draft.hasBothNames else {
            problem = "Add your first and last name so hosts know who is coming."
            return
        }
        problem = nil
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await save(draft)
                dismiss()
            } catch {
                problem = AuthCopy.describe(error)
            }
        }
    }
}
