import BetterGuestsUI
import SwiftUI

struct TripDetailView: View {
    let booking: Booking
    let api: MemberAPI
    let listing: Listing?
    let showListing: (Listing) -> Void
    let message: () -> Void

    @State private var stay: TripStay?
    @State private var showsLeaving = false
    @State private var stub: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: BGSpace.control) {
                    BGTopBar("Your trip", onBack: { dismiss() })
                    listingCard
                    tripCard
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .task {
                stay = try? await api.stay(bookingID: booking.id)
                guard LaunchOptions.string("scroll") == "end" else { return }
                try? await Task.sleep(for: .milliseconds(500))
                proxy.scrollTo("end", anchor: .bottom)
            }
        }
        .solidStatusBar()
        .background(BGColor.ground)
        .toolbar(.hidden, for: .navigationBar)
        .stubNotice($stub)
    }

    private var listingCard: some View {
        Button {
            if let listing { showListing(listing) }
        } label: {
            HStack(spacing: 18) {
                CoverThumb(url: listing?.cardPhotoURLs.first, side: 88)
                VStack(alignment: .leading, spacing: 3) {
                    Text(booking.listingTitle).font(BGFont.sans(16, weight: .semibold))
                    Text(booking.place).font(BGFont.sans(14)).foregroundStyle(BGColor.ink2)
                    Text(listing == nil ? "This listing is no longer shown" : "View listing ›")
                        .font(BGFont.sans(13, weight: .medium))
                        .padding(.top, 4)
                }
                .foregroundStyle(BGColor.ink)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .liftedCard(radius: BGRadius.card)
        }
        .buttonStyle(BGPressStyle())
        .disabled(listing == nil)
    }

    private var tripCard: some View {
        let model = TripCardModel(booking: booking, stay: stay)
        return VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text(model.headline)
                    .font(BGFont.sans(20, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                if !model.note.isEmpty {
                    Text(model.note).font(BGFont.sans(15)).foregroundStyle(BGColor.ink2)
                }
            }
            action(model.action)
            if let address = stay?.address, !address.lines.isEmpty { addressPart(address) }
            if booking.status == .confirmed, stay?.phase != "checked_out", let arrival = stay?.arrival {
                arrivalPart(arrival)
            }
            if !model.steps.isEmpty { steps(model.steps) }
            money(model)
            VStack(spacing: 10) {
                BGButton(LocalizedStringKey("Message \(booking.host)"), variant: .secondary, fullWidth: true, action: message)
                if model.canWithdraw {
                    BGButton("Cancel request", variant: .danger, fullWidth: true) {
                        stub = "Cancelling is not connected. Nothing was changed."
                    }
                }
            }
        }
        .foregroundStyle(BGColor.ink)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liftedCard()
    }

    @ViewBuilder
    private func action(_ action: TripAction) -> some View {
        switch action {
        case .none:
            EmptyView()
        case .pay:
            primary("Pay to confirm", "Payments are not in the app yet. You were not charged.")
        case .checkIn:
            primary("Check in", "Check-in is not connected. Nothing was sent.")
        case .checkout:
            primary("Start checkout", "Checkout steps and task photos are not in the app yet.")
        case .review:
            primary("Leave a review", "Reviews are not in the app yet.")
        case .rebook:
            BGButton(booking.status == .completed ? "Book again" : "Try other dates", variant: .accent, fullWidth: true) {
                if let listing { showListing(listing) } else { stub = "This listing is no longer shown." }
            }
        }
    }

    private func primary(_ label: LocalizedStringKey, _ explanation: String) -> some View {
        BGButton(label, variant: .accent, fullWidth: true) { stub = explanation }
    }

    private func part<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            BGDivider().padding(.bottom, 8)
            Text(title).font(BGFont.sans(16, weight: .semibold)).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func addressPart(_ address: TripStay.Address) -> some View {
        part("Address") {
            Text(address.lines.joined(separator: "\n")).font(BGFont.sans(15))
            BGButton("Open in Maps", variant: .link, size: .sm) {
                var components = URLComponents(string: "https://maps.apple.com/")
                components?.queryItems = [URLQueryItem(name: "q", value: address.lines.joined(separator: ", "))]
                if let url = components?.url { openURL(url) }
            }
            .padding(.leading, -4)
        }
    }

    private func arrivalPart(_ arrival: TripStay.Arrival) -> some View {
        part("Getting in") {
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
                line("Wi-Fi", name)
                if let password = arrival.wifiPassword, !password.isEmpty { line("Password", password) }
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

    private func steps(_ steps: [TripStep]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            BGDivider()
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

    private func money(_ model: TripCardModel) -> some View {
        VStack(spacing: 10) {
            BGDivider().padding(.bottom, 6)
            let nights = "\(booking.nights) night\(booking.nights == 1 ? "" : "s")"
            line(
                "\(Money.format(cents: booking.nightlyPriceCents)) × \(nights)",
                Money.format(cents: booking.nightlyPriceCents * booking.nights)
            )
            if let fee = booking.cleaningFeeCents, fee > 0 {
                line("Cleaning fee, back with chore photos", Money.format(cents: fee))
            }
            line(model.totalLabel, Money.format(cents: booking.totalCents), weight: .semibold)
        }
    }

    private func line(_ label: String, _ value: String, weight: Font.Weight = .regular) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label).font(BGFont.sans(15, weight: weight))
            Spacer(minLength: 0)
            Text(value).font(BGFont.sans(15, weight: weight)).monospacedDigit().textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }
}
