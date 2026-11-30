import BetterGuestsUI
import SwiftUI

private enum BookingEditor: String, Identifiable {
    case dates, guests

    var id: String { rawValue }
}

struct BookingView: View {
    let listing: Listing
    let client: APIClient

    @State private var selection: DateSelection
    @State private var guests: GuestCounts
    @State private var booked: [BookedRange] = []
    @State private var availabilityFailed = false
    @State private var editor = LaunchOptions.string("editor").flatMap(BookingEditor.init(rawValue:))
    @State private var asksSignIn = false
    @State private var stub: String?
    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss

    init(listing: Listing, client: APIClient, dates: DateSelection = DateSelection(), guests: GuestCounts = GuestCounts()) {
        self.listing = listing
        self.client = client
        var party = guests
        party.adults = max(party.adults, 1)
        _selection = State(initialValue: dates)
        _guests = State(initialValue: party)
    }

    private var minimumNights: Int { max(listing.minimumNights ?? 1, 1) }

    private var isBookable: Bool {
        guard let start = selection.start, let end = selection.end, listing.price != nil else { return false }
        return selection.nights >= minimumNights
            && start >= .today
            && !booked.contains { $0.overlaps(from: start, to: end) }
            && guests.seated <= (listing.maxGuests ?? guests.seated)
    }

    var body: some View {
        VStack(spacing: 0) {
            BGTopBar("Confirm and pay", onBack: { dismiss() }, isClose: true)
                .padding(.horizontal, 16)
                .padding(.top, 16)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: BGSpace.control) {
                        stayCard
                        priceCard
                        paymentCard.id("payment")
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, BGSpace.card)
                }
                .scrollIndicators(.hidden)
                .task {
                    guard LaunchOptions.string("scroll") == "payment" else { return }
                    try? await Task.sleep(for: .milliseconds(600))
                    proxy.scrollTo("payment", anchor: .bottom)
                }
            }
        }
        .background(BGColor.ground)
        .sheet(item: $editor) { editorSheet($0) }
        .signInNotice(isPresented: $asksSignIn)
        .stubNotice($stub)
        .task { await loadAvailability() }
    }

    private var stayCard: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            HStack(spacing: 14) {
                CoverThumb(url: listing.cardPhotoURLs.first, side: 88, radius: 16)
                VStack(alignment: .leading, spacing: 3) {
                    Text(listing.title).font(BGFont.sans(16, weight: .semibold))
                    Text(listing.place).font(BGFont.sans(13)).foregroundStyle(BGColor.ink2)
                    if let rating = listing.rating, rating.count > 0 {
                        Text("★ \(rating.average.formatted(.number.precision(.fractionLength(2)))) (\(rating.count))")
                            .font(BGFont.sans(13))
                            .foregroundStyle(BGColor.ink2)
                    }
                }
                Spacer(minLength: 0)
            }
            block("Cancellation") {
                if let start = selection.start {
                    let note = CancellationNote(checkIn: start)
                    Text("\(note.lead) \(Text(note.strong).font(BGFont.sans(14, weight: .semibold))).")
                        .font(BGFont.sans(14))
                }
                Text(cancellationTerms)
                    .font(BGFont.sans(13))
                    .foregroundStyle(BGColor.ink2)
            }
            changeable("Dates", value: selection.end == nil ? "Add dates" : selection.summary, label: "Change dates") {
                editor = .dates
            }
            if availabilityFailed {
                Text("We could not check which dates are taken.")
                    .font(BGFont.sans(13))
                    .foregroundStyle(BGColor.error)
            }
            changeable("Guests", value: guests.summary, label: "Change guests") { editor = .guests }
        }
        .foregroundStyle(BGColor.ink)
        .padding(BGSpace.control)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liftedCard()
    }

    private var cancellationTerms: String {
        let half = listing.cleaningFeeCents > 0
            ? "of the nightly price back, plus the whole cleaning fee"
            : "back"
        return "Your host has 12 hours to answer. Full refund if you cancel within 4 hours of approval, or 5 or more days before check-in. After that you get half \(half). No automatic refund after check-in. Entry details show once free cancellation has ended."
    }

    private var priceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Price details")
                .font(BGFont.sans(16, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            if let price = listing.price, selection.nights > 0 {
                let nightsTotal = price.nightlyCents * selection.nights
                line(
                    "\(selection.nights) \(selection.nights == 1 ? "night" : "nights") × \(Money.format(cents: price.nightlyCents))",
                    Money.format(cents: nightsTotal)
                )
                if listing.cleaningFeeCents > 0 {
                    line("Cleaning fee", Money.format(cents: listing.cleaningFeeCents))
                }
                BGDivider()
                line("Total USD", Money.format(cents: nightsTotal + listing.cleaningFeeCents), weight: .semibold)
                if listing.cleaningFeeCents > 0 {
                    Text("Send a photo of each chore from checkout day, within 24 hours of checkout, to get the cleaning fee back. It counts unless your host rejects it. Your host keeps the share for a chore with no photo or a rejected one.")
                        .font(BGFont.sans(13))
                        .foregroundStyle(BGColor.ink2)
                }
            } else {
                Text(minimumNights > 1 ? "Pick at least \(minimumNights) nights to see your total." : "Pick your dates to see your total.")
                    .font(BGFont.sans(14))
                    .foregroundStyle(BGColor.ink2)
            }
        }
        .foregroundStyle(BGColor.ink)
        .padding(BGSpace.control)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liftedCard()
    }

    private var paymentCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Payment method")
                .font(BGFont.sans(16, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            BGBanner(message: "Card payments are not in the app yet. Nothing is charged or held here.")
            Text("We hold the total when you book. You are charged only if your host approves. If they do not, the hold is released.")
                .font(BGFont.sans(13))
                .foregroundStyle(BGColor.ink2)
            BGButton("Confirm and pay", fullWidth: true) {
                if session.user == nil {
                    asksSignIn = true
                } else {
                    stub = "Booking and payment are not connected yet. No request was sent."
                }
            }
            .disabled(!isBookable)
        }
        .foregroundStyle(BGColor.ink)
        .padding(BGSpace.control)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liftedCard()
    }

    private func block<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            BGDivider().padding(.bottom, 8)
            Text(title).font(BGFont.sans(15, weight: .semibold))
            content()
        }
    }

    private func changeable(_ title: String, value: String, label: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 14) {
            BGDivider()
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(BGFont.sans(15, weight: .semibold))
                    Text(value).font(BGFont.sans(14))
                }
                Spacer()
                BGButton("Change", variant: .secondary, size: .sm, action: action)
                    .accessibilityLabel(Text(label))
            }
        }
    }

    private func line(_ title: String, _ value: String, weight: Font.Weight = .regular) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
            Spacer()
            Text(value).monospacedDigit()
        }
        .font(BGFont.sans(14, weight: weight))
    }

    @ViewBuilder
    private func editorSheet(_ editor: BookingEditor) -> some View {
        switch editor {
        case .dates:
            DatesSheet(selection: $selection, booked: booked, minimumNights: minimumNights)
        case .guests:
            VStack(alignment: .leading, spacing: BGSpace.control) {
                SheetHeading(title: "Guests")
                GuestStepper(
                    guests: $guests,
                    maximum: listing.maxGuests ?? 16,
                    minimumAdults: 1,
                    petsAllowed: listing.allowsPets
                )
                Text("This place has a maximum of \(listing.maxGuests ?? 16) guests, not including infants.\(listing.allowsPets ? "" : " Pets aren't allowed.")")
                    .font(BGFont.sans(13))
                    .foregroundStyle(BGColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(BGSpace.card)
            .presentationDetents([.fraction(0.65), .large])
            .presentationBackground(BGColor.ground)
            .presentationCornerRadius(BGRadius.sheet)
        }
    }

    private func loadAvailability() async {
        do {
            booked = try await client.bookedDates(listingID: listing.id)
            availabilityFailed = false
        } catch is CancellationError {
        } catch {
            availabilityFailed = true
        }
    }
}

struct SheetHeading: View {
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack {
            Text(title)
                .font(BGFont.sans(24, weight: .medium))
                .tracking(-1)
                .foregroundStyle(BGColor.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            BGCloseButton { dismiss() }
        }
    }
}

struct DatesSheet: View {
    @Binding var selection: DateSelection
    let booked: [BookedRange]
    let minimumNights: Int
    @Environment(\.dismiss) private var dismiss

    private var headline: String {
        if selection.nights > 0 { return "\(selection.nights) \(selection.nights == 1 ? "night" : "nights")" }
        return selection.start == nil ? "Select dates" : "Select checkout"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            SheetHeading(title: headline)
            Text(selection.start == nil ? "Add your travel dates for exact pricing" : selection.summary)
                .font(BGFont.sans(14))
                .foregroundStyle(BGColor.ink2)
            RangeCalendar(selection: $selection, booked: booked, minimumNights: minimumNights)
            HStack {
                BGButton("Clear dates", variant: .ghost, size: .md) { selection = DateSelection() }
                Spacer()
                BGButton("Save dates", size: .md) { dismiss() }
                    .disabled(selection.end == nil)
            }
        }
        .padding(BGSpace.card)
        .presentationBackground(BGColor.ground)
        .presentationCornerRadius(BGRadius.sheet)
    }
}
