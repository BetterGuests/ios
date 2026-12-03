import BetterGuestsUI
import SwiftUI
import UIKit

struct GuideSheet: View {
    let guide: Guide

    @State private var current: Int? = 0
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
    }

    private func slide(_ step: Guide.Step, position: Int) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                art(step)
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
    private func art(_ step: Guide.Step) -> some View {
        Image("guide-\(step.art)")
            .resizable()
            .scaledToFit()
            .frame(maxWidth: 340)
            .padding(24)
            .accessibilityHidden(true)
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
