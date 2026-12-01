import BetterGuestsUI
import SwiftUI
import UIKit

struct GuideSheet: View {
    let guide: Guide

    @State private var current: Int? = 0
    @State private var payouts = 0
    @Environment(\.dismiss) private var dismiss

    private var index: Int { current ?? 0 }
    private var isLast: Bool { index >= guide.steps.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            BGTopBar(guide.title, isHeading: true, onBack: { dismiss() }, isClose: true)
                .padding(.horizontal, 16)
                .padding(.top, 20)
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(Array(guide.steps.enumerated()), id: \.element.id) { position, step in
                        slide(step, position: position)
                            .containerRelativeFrame(.horizontal)
                            .id(position)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $current)
            .scrollIndicators(.hidden)
            footer
        }
        .foregroundStyle(BGColor.ink)
        .presentationBackground(BGColor.ground)
        .presentationCornerRadius(BGRadius.sheet)
        .presentationDragIndicator(.visible)
        .task {
            guard let wanted = LaunchOptions.string("guidestep").flatMap(Int.init) else { return }
            try? await Task.sleep(for: .milliseconds(600))
            go(to: wanted)
        }
        .task(id: current) {
            guard guide.steps.indices.contains(index), guide.steps[index].art == "refund" else { return }
            try? await Task.sleep(for: .milliseconds(250))
            payouts += 1
        }
    }

    private func slide(_ step: Guide.Step, position: Int) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                art(step, isCurrent: position == index)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 280)
                    .background(BGColor.sand)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Step \(position + 1) of \(guide.steps.count)")
                        .font(BGFont.sans(13, weight: .medium))
                        .foregroundStyle(BGColor.ink3)
                    Text(step.title)
                        .font(BGFont.sans(32, relativeTo: .title))
                        .tracking(-0.96)
                        .accessibilityAddTraits(.isHeader)
                    Text(step.body)
                        .font(BGFont.sans(17))
                        .lineSpacing(4)
                        .foregroundStyle(BGColor.ink2)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder
    private func art(_ step: Guide.Step, isCurrent: Bool) -> some View {
        if step.art == "tasks" {
            ChoreTickList(isActive: isCurrent).padding(16)
        } else {
            Image("guide-\(step.art)")
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 340)
                .padding(24)
                .celebration(.cardMoneyRain, trigger: step.art == "refund" ? payouts : 0)
                .accessibilityHidden(true)
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Button { go(to: index - 1) } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .medium))
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(BGPressStyle())
            .foregroundStyle(BGColor.ink2)
            .opacity(index > 0 ? 1 : 0)
            .disabled(index == 0)
            .accessibilityLabel(Text("Back"))
            HStack(spacing: 8) {
                ForEach(guide.steps.indices, id: \.self) { position in
                    Capsule()
                        .fill(position == index ? BGColor.ink : BGColor.ink.opacity(0.28))
                        .frame(width: position == index ? 22 : 8, height: 8)
                }
            }
            .animation(BGMotion.card, value: index)
            .accessibilityHidden(true)
            Spacer()
            BGButton(isLast ? "Got it" : "Next", variant: .leather, size: .md) {
                if isLast { dismiss() } else { go(to: index + 1) }
            }
        }
        .padding(16)
        .overlay(alignment: .top) { BGColor.hairline.frame(height: 1) }
    }

    private func go(to position: Int) {
        withAnimation(BGMotion.card) {
            current = min(guide.steps.count - 1, max(0, position))
        }
    }
}

private struct ChoreTickList: View {
    let isActive: Bool

    @State private var ticked = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let chores = [
        (art: "chore-task-dishwasher.png", label: "Run the dishwasher"),
        (art: "chore-task-strip-bed.png", label: "Strip the beds"),
        (art: "chore-task-take-out-trash.png", label: "Take out the trash"),
        (art: "chore-task-light-switch.png", label: "Lights off"),
    ]

    var body: some View {
        VStack(spacing: 12) {
            ForEach(Array(Self.chores.enumerated()), id: \.offset) { position, chore in
                HStack(spacing: 12) {
                    Image(uiImage: .bundled(chore.art))
                        .resizable()
                        .scaledToFit()
                        .frame(width: 56, height: 56)
                        .accessibilityHidden(true)
                    Text(chore.label).font(BGFont.sans(15, weight: .medium))
                    Spacer(minLength: 0)
                    BGCheckMark(isChecked: position < ticked, size: 26)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
                .liftedCard(radius: BGRadius.card)
            }
        }
        .frame(maxWidth: 360)
        .task(id: isActive) {
            guard isActive else { return }
            if reduceMotion {
                ticked = Self.chores.count
                return
            }
            ticked = 0
            for count in 1...Self.chores.count {
                try? await Task.sleep(for: .milliseconds(count == 1 ? 600 : 550))
                guard !Task.isCancelled else { return }
                ticked = count
            }
        }
    }
}
