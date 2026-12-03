import BetterGuestsUI
import SwiftUI

/// "ID verified": a short confirming beat, then the stamp. Mirrors the web app's `VerifiedBadgeOverlay`.
struct VerifiedBadgeOverlay: View {
    let close: () -> Void

    @State private var stampReady = false
    @State private var confetti = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let confirmBeat = Duration.milliseconds(1400)

    var body: some View {
        ZStack {
            BGColor.ground.opacity(0.72)
                .background(.ultraThinMaterial)
                .ignoresSafeArea()
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            VStack(spacing: 12) {
                Group {
                    if stampReady {
                        BGVerifiedStamp(size: 80)
                    } else {
                        ProgressView().controlSize(.large).frame(width: 80, height: 80)
                    }
                }
                Text(stampReady ? "ID verified" : "Confirming your ID")
                    .font(BGFont.sans(22, weight: .medium, relativeTo: .title2))
                    .foregroundStyle(BGColor.ink)
                    .accessibilityAddTraits(.isHeader)
                BGButton("Continue", size: .md, action: close)
                    .disabled(!stampReady)
            }
            .padding(16)
            .frame(maxWidth: 360)
            .liftedCard(radius: BGRadius.card)
            .padding(.horizontal, 24)
        }
        .celebration(.confetti, trigger: confetti)
        .task {
            if !reduceMotion { try? await Task.sleep(for: Self.confirmBeat) }
            stampReady = true
            confetti += 1
        }
    }
}
