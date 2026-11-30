import BetterGuestsUI
import SwiftUI

struct ConfirmDelete: View {
    let title: String
    let message: String
    var isBusy = false
    var error: String?
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        ZStack {
            Color(red: 21 / 255, green: 18 / 255, blue: 15 / 255)
                .opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture(perform: onCancel)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: BGSpace.control) {
                HStack(alignment: .top, spacing: 8) {
                    Text(title)
                        .font(BGFont.sans(22, weight: .semibold, relativeTo: .title2))
                        .foregroundStyle(BGColor.ink)
                        .padding(.top, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                    BGCloseButton(tone: .bare, action: onCancel)
                }
                Text(message)
                    .font(BGFont.sans(15))
                    .foregroundStyle(BGColor.ink2)
                if let error {
                    Text(error)
                        .font(BGFont.sans(15))
                        .foregroundStyle(BGColor.error)
                }
                HStack(spacing: 10) {
                    Spacer()
                    BGButton("Cancel", variant: .deny, size: .md, action: onCancel)
                        .disabled(isBusy)
                    BGButton(isBusy ? "Deleting…" : "Delete", variant: .dangerSoft, size: .md, action: onConfirm)
                        .disabled(isBusy)
                }
                .padding(.top, 4)
            }
            .padding(.leading, 24)
            .padding(.trailing, 16)
            .padding(.top, 16)
            .padding(.bottom, 20)
            .background(BGColor.card, in: RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous))
            .shadow(color: .black.opacity(0.28), radius: 30, y: 20)
            .frame(maxWidth: 440)
            .padding(.horizontal, 16)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape, onCancel)
        }
    }
}
