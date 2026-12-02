import BetterGuestsUI
import SwiftUI

struct WishlistNameSheet: View {
    let title: String
    let confirmLabel: String
    let initial: String
    let submit: (String) -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var name: String

    init(title: String, confirmLabel: String, initial: String = "", submit: @escaping (String) -> Bool) {
        self.title = title
        self.confirmLabel = confirmLabel
        self.initial = initial
        self.submit = submit
        _name = State(initialValue: initial)
    }

    private var cleaned: String { WishlistRules.cleanName(name) }
    private var canSubmit: Bool { !cleaned.isEmpty && cleaned != initial }

    var body: some View {
        VStack(spacing: 0) {
            WishlistSheetHeader(title: title, close: { dismiss() })
            BGDivider()
            BGTextField("Name", text: $name, helper: "\(name.count)/\(WishlistRules.nameMax) characters")
                .submitLabel(.done)
                .onSubmit(confirm)
                .onChange(of: name) { _, value in
                    if value.count > WishlistRules.nameMax { name = String(value.prefix(WishlistRules.nameMax)) }
                }
                .padding(24)
            Spacer(minLength: 0)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            BGButton(LocalizedStringKey(confirmLabel), variant: .dark, fullWidth: true, action: confirm)
                .disabled(!canSubmit)
                .padding(.horizontal, 24)
                .padding(.bottom, 8)
        }
        .background(BGColor.ground)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(BGRadius.sheet)
        .presentationBackground(BGColor.ground)
    }

    private func confirm() {
        guard canSubmit else { return }
        if submit(name) { dismiss() }
    }
}
