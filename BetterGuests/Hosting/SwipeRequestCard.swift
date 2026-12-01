import BetterGuestsUI
import SwiftUI

struct SwipeRequestCard: View {
    enum Busy: Equatable {
        case answering(Verdict)
        case messaging
    }

    let request: Booking
    let api: MemberAPI
    let busy: Busy?
    let onApprove: () -> Void
    let onDeny: (String) -> Void
    let onDetails: () -> Void
    let onMessage: () -> Void
    let onSkip: (() -> Void)?

    @State private var reputation = GuestReputation()
    @State private var denying = LaunchOptions.flag("denying")
    @State private var reason = ""
    @State private var offset: CGFloat = 0
    @State private var width: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let leavingShare: CGFloat = 0.4
    private static let leavingTilt = 6.0

    private var leaving: Verdict? {
        if case .answering(let verdict) = busy { return verdict }
        return nil
    }

    private var leaning: Verdict? { leaving ?? Swipe.verdict(offset: offset, width: width) }
    private var canSwipe: Bool { busy == nil && !denying }

    private var shift: CGFloat {
        guard let leaving else { return offset }
        if reduceMotion { return 0 }
        return (leaving == .approve ? 1 : -1) * width * Self.leavingShare
    }

    private var tilt: Double {
        guard let leaving else { return Double(offset) * Swipe.tiltPerPoint }
        if reduceMotion { return 0 }
        return (leaving == .approve ? 1 : -1) * Self.leavingTilt
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            swipeArea
            if denying { denial } else { choices }
        }
        .foregroundStyle(BGColor.ink)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            BGShadow.rest(RoundedRectangle(cornerRadius: BGRadius.actionCard, style: .continuous).fill(BGColor.card))
        }
        .overlay(alignment: .topTrailing) { stamp }
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
        .offset(x: shift)
        .rotationEffect(.degrees(tilt))
        .opacity(leaving == nil ? 1 : 0.5)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: leaving)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Request from \(request.guest)"))
        .loadsReputation(bookingID: request.id, api: api, into: $reputation)
    }

    private var swipeArea: some View {
        VStack(alignment: .leading, spacing: 4) {
            guest
            facts
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .sidewaysDrag(isEnabled: canSwipe, onMove: { offset = $0 }, onEnd: finishSwipe)
    }

    private var guest: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(request.guest)
                .font(BGFont.sans(24, weight: .semibold, relativeTo: .title2))
                .accessibilityAddTraits(.isHeader)
            if request.guestVerified == true {
                Label {
                    Text("Verified guest")
                } icon: {
                    BGVerifiedStamp(size: 18)
                }
                .font(BGFont.sans(13, weight: .medium))
                .foregroundStyle(BGColor.bubbleSent)
            }
            if let reviews = reputation.reviews {
                GuestRatingLine(reviews: reviews, guestName: request.guest)
            }
        }
    }

    @ViewBuilder
    private var facts: some View {
        if let summary = reputation.summary, let text = summary.text {
            GuestSummaryCard(summary: summary, text: text).padding(.vertical, 4)
        }
        Text(request.listingTitle)
            .font(BGFont.sans(14))
            .foregroundStyle(BGColor.ink2)
        Text(request.dateRange)
            .font(BGFont.sans(18))
        Text("\(request.nights) \(request.nights == 1 ? "night" : "nights") · \(Money.format(cents: request.totalCents))")
            .font(BGFont.sans(14))
            .foregroundStyle(BGColor.ink2)
        if let fee = request.cleaningFeeCents, fee > 0 {
            Text("Includes a \(Money.format(cents: fee)) cleaning fee, refunded for chore photos you do not reject.")
                .font(BGFont.sans(14))
                .foregroundStyle(BGColor.ink2)
        }
    }

    private var denial: some View {
        VStack(alignment: .leading, spacing: 12) {
            DenyReasonField(guest: request.guest, reason: $reason)
            HStack(spacing: 8) {
                TapOnly({ onDeny(reason) }) { tap in
                    BGButton("Deny request", variant: .deny, size: .md, isLoading: leaving == .deny, action: tap)
                }
                .disabled(RequestAnswer.written(reason).isEmpty || busy == .messaging)
                BGButton("Back", variant: .ghost, size: .md) { denying = false }
                    .disabled(busy != nil)
            }
        }
        .padding(.top, 14)
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                TapOnly({ denying = true }) { tap in
                    BGButton("Deny", variant: .deny, size: .md, fullWidth: true, action: tap)
                }
                .disabled(busy != nil)
                TapOnly(onApprove) { tap in
                    BGButton("Approve", variant: .approve, size: .md, isLoading: leaving == .approve, fullWidth: true, action: tap)
                }
                .disabled(busy != nil)
            }
            .padding(.top, 14)
            Text("Swipe right to approve, left to deny.")
                .font(BGFont.sans(13))
                .foregroundStyle(BGColor.ink2)
                .frame(maxWidth: .infinity)
            BGButton("Details", variant: .link, size: .md, action: onDetails)
                .padding(.leading, -4)
                .disabled(busy != nil)
                .accessibilityLabel(Text("Full request details"))
            HStack(spacing: 8) {
                BGButton("Message", variant: .ghost, size: .md, isLoading: busy == .messaging, action: onMessage)
                    .disabled(busy != nil)
                if let onSkip {
                    BGButton("Skip", variant: .ghost, size: .md, action: onSkip)
                        .disabled(busy != nil)
                }
            }
        }
    }

    @ViewBuilder
    private var stamp: some View {
        if let leaning {
            let color = leaning == .approve ? BGColor.ink : BGColor.error
            Text(leaning == .approve ? "Approve" : "Deny")
                .font(BGFont.sans(15, weight: .semibold))
                .foregroundStyle(color)
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
                .overlay { Capsule().strokeBorder(color, lineWidth: 2) }
                .padding(18)
                .accessibilityHidden(true)
        }
    }

    private func finishSwipe(_ across: CGFloat?) {
        let verdict = across.flatMap { Swipe.verdict(offset: $0, width: width) }
        settle()
        guard canSwipe else { return }
        switch verdict {
        case .approve: onApprove()
        case .deny: denying = true
        case nil: break
        }
    }

    private func settle() {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { offset = 0 }
    }
}
