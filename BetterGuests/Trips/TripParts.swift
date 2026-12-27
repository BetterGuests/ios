import BetterGuestsUI
import SwiftUI

struct TripHeader: View {
    let card: TripCardModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(card.headline)
                .font(BGFont.sans(28, weight: .medium, relativeTo: .title))
                .tracking(-1.1)
                .accessibilityAddTraits(.isHeader)
            if !card.note.isEmpty {
                Text(card.note).font(BGFont.sans(15)).foregroundStyle(BGColor.ink2)
            }
        }
    }
}

struct TripActionButton: View {
    let model: TripModel
    let action: TripAction
    let listing: Listing?
    let actions: TripActions

    private var booking: Booking { model.booking }

    var body: some View {
        switch action {
        case .none:
            EmptyView()
        case .pay:
            BGButton(
                LocalizedStringKey("Continue to pay \(Money.format(cents: booking.totalCents))"),
                variant: .accent,
                size: .md,
                isLoading: model.busy == .paying,
                fullWidth: true
            ) {
                Task { await model.pay() }
            }
        case .checkIn:
            BGButton("Check in", variant: .accent, size: .md, isLoading: model.busy == .checkingIn, fullWidth: true) {
                Task { await model.checkIn() }
            }
        case .checkout:
            primary(model.stay?.phase == "checked_out" ? "Finish checkout" : "Start checkout") {
                actions.checkout(booking)
            }
        case .review:
            primary("Leave a review") { actions.review(booking.id) }
        case .seeReviews:
            BGButton("See reviews", variant: .secondary, size: .md, fullWidth: true) {
                actions.review(booking.id)
            }
        case .rebook:
            primary(booking.status == .completed ? "Book again" : "Try other dates") {
                if let listing { actions.showListing(listing) } else { BGErrorToast.show("This stay is no longer listed.") }
            }
        }
    }

    private func primary(_ label: String, action: @escaping () -> Void) -> some View {
        BGButton(LocalizedStringKey(label), variant: .accent, size: .md, fullWidth: true, action: action)
    }
}

struct TripPart<Content: View>: View {
    var title: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            BGDivider().padding(.bottom, 6)
            if let title {
                Text(title).font(BGFont.sans(16, weight: .semibold)).accessibilityAddTraits(.isHeader)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TripLine: View {
    let label: String
    let value: String
    var weight = Font.Weight.regular

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label).font(BGFont.sans(15, weight: weight))
            Spacer(minLength: 0)
            Text(value).font(BGFont.sans(15, weight: weight)).monospacedDigit().textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }
}

struct TripAddressPart: View {
    let address: TripStay.Address

    @Environment(\.openURL) private var openURL

    var body: some View {
        TripPart(title: "Address") {
            Text(address.lines.joined(separator: "\n")).font(BGFont.sans(15))
            BGButton("Open in Maps", variant: .link, size: .sm) {
                var components = URLComponents(string: "https://maps.apple.com/")
                components?.queryItems = [URLQueryItem(name: "q", value: address.lines.joined(separator: ", "))]
                if let url = components?.url { openURL(url) }
            }
            .padding(.leading, -4)
        }
    }
}

struct TripArrivalPart: View {
    let title: String
    let arrival: TripStay.Arrival

    @State private var showsLeaving = LaunchOptions.flag("leaving")

    var body: some View {
        TripPart(title: title) {
            if let code = arrival.entryCode, !code.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Entry code").font(BGFont.sans(13)).foregroundStyle(BGColor.ink2)
                    Text(code).font(BGFont.sans(20, weight: .semibold)).monospacedDigit().textSelection(.enabled)
                }
            }
            if let words = arrival.entryInstructions, !words.isEmpty {
                Text(words).font(BGFont.sans(15))
            }
            if let name = arrival.wifiName, !name.isEmpty {
                TripLine(label: "Wi-Fi", value: name)
                if let password = arrival.wifiPassword, !password.isEmpty {
                    TripLine(label: "Password", value: password)
                }
            }
            if let leaving = arrival.checkoutInstructions, !leaving.isEmpty {
                DisclosureGroup(isExpanded: $showsLeaving) {
                    Text(leaving)
                        .font(BGFont.sans(15))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
                } label: {
                    Text("Before you leave").font(BGFont.sans(15, weight: .medium))
                }
                .frame(minHeight: 44)
            }
        }
    }
}

struct TripStepsPart: View {
    let steps: [TripStep]

    var body: some View {
        TripPart {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(steps) { step in
                    HStack(alignment: .top, spacing: 12) {
                        mark(step.state)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(step.label)
                                .font(BGFont.sans(15, weight: step.state == .now ? .semibold : .regular))
                                .foregroundStyle(step.state == .todo ? BGColor.ink2 : BGColor.ink)
                            if !step.detail.isEmpty {
                                Text(step.detail).font(BGFont.sans(13)).foregroundStyle(BGColor.ink2)
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(step.state == .done ? Text("Done") : Text(""))
                }
            }
        }
    }

    private func mark(_ state: TripStep.State) -> some View {
        Circle()
            .fill(state == .done ? BGColor.primary : .clear)
            .overlay {
                if state == .done {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(BGColor.onPrimary)
                } else {
                    Circle().strokeBorder(state == .now ? BGColor.accent : BGColor.clear, lineWidth: 2)
                }
            }
            .frame(width: 20, height: 20)
            .accessibilityHidden(true)
    }
}

struct TripMoneyLines: View {
    let booking: Booking
    let card: TripCardModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if card.steps.isEmpty {
                TripLine(label: "Dates", value: booking.dateRange)
            }
            TripLine(label: booking.stayLine, value: Money.format(cents: booking.listedStayCents))
            if let discount = booking.discount {
                TripLine(label: discount.line, value: discount.amount)
            }
            TripLine(label: "Total", value: Money.format(cents: booking.totalCents), weight: .semibold)
        }
    }
}

struct PlainConfirmation: ViewModifier {
    @Binding var isPresented: Bool
    let title: String
    let message: String
    let confirmLabel: String
    let cancelLabel: String
    var busyLabel = "Deleting…"
    var isBusy = false
    let onConfirm: () -> Void

    func body(content: Content) -> some View {
        content.fullScreenCover(isPresented: $isPresented) {
            ConfirmDelete(
                title: title,
                message: message,
                isBusy: isBusy,
                confirmLabel: confirmLabel,
                busyLabel: busyLabel,
                cancelLabel: cancelLabel,
                onCancel: { if !isBusy { Transaction.still { isPresented = false } } },
                onConfirm: onConfirm
            )
            .presentationBackground(.clear)
        }
    }
}

extension Transaction {
    @MainActor
    static func still(_ change: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }
}
