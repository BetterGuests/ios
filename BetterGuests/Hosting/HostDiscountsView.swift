import BetterGuestsUI
import SwiftUI

struct HostDiscountsView: View {
    @State private var model: DiscountTiersModel
    @Environment(\.dismiss) private var dismiss

    init(api: MemberAPI) {
        _model = State(initialValue: DiscountTiersModel(api: api))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BGSpace.card) {
                BGTopBar("Guest discounts", isHeading: true, onBack: { dismiss() })
                if let draft = model.draft {
                    VStack(spacing: 0) {
                        ForEach(Array(draft.tiers.enumerated()), id: \.element.id) { index, tier in
                            row(tier, in: draft, divider: index > 0)
                        }
                    }
                    BGButton("Save", size: .md, isLoading: model.isSaving, fullWidth: true) {
                        Task { await model.save() }
                    }
                    .disabled(!model.isChanged || model.isSaving)
                } else if model.isLoading {
                    ForEach(0..<4, id: \.self) { _ in BGSkeleton(height: 44, radius: 12) }
                } else {
                    BGButton("Try again", variant: .secondary, size: .md, fullWidth: true) {
                        Task { await model.load() }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
        .background(BGColor.ground)
        .solidStatusBar()
        .toolbar(.hidden, for: .navigationBar)
        .errorToast(model.problem)
        .task { await model.load() }
    }

    private func row(_ tier: DiscountTier, in draft: DiscountTiers, divider: Bool) -> some View {
        HStack(spacing: 14) {
            Text(tier.label)
                .font(BGFont.sans(15, weight: .medium))
                .foregroundStyle(BGColor.ink)
            Spacer()
            StepperButton(symbol: "minus", label: "Less for \(tier.label.lowercased())", enabled: draft.canLower(tier.tier)) {
                step(tier.tier, by: -1)
            }
            Text("\(tier.percent)%")
                .font(BGFont.sans(15))
                .monospacedDigit()
                .foregroundStyle(BGColor.ink)
                .frame(minWidth: 44)
            StepperButton(symbol: "plus", label: "More for \(tier.label.lowercased())", enabled: draft.canRaise(tier.tier)) {
                step(tier.tier, by: 1)
            }
        }
        .padding(.vertical, 12)
        .overlay(alignment: .top) {
            if divider { BGColor.hairline.frame(height: 1) }
        }
    }

    private func step(_ tier: String, by amount: Int) {
        guard var draft = model.draft else { return }
        draft.set(tier, to: draft.percent(tier) + amount)
        model.draft = draft
    }
}
