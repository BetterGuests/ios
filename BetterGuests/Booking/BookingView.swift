import BetterGuestsUI
import SwiftUI

private struct QuoteRequest: Hashable {
    let dates: StayDates?
    let attempt: Int
}

private struct QuoteReply {
    let dates: StayDates
    let quote: Quote?
}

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
    @State private var quoteReply: QuoteReply?
    @State private var quoteAttempt = 0
    @State private var editor = LaunchOptions.string("editor").flatMap(BookingEditor.init(rawValue:))
    @State private var asksSignIn = false
    @State private var isSending = false
    @State private var isRequested = false
    @State private var needsBasics = false
    @State private var needsID = false
    @State private var finishedBlocks: Set<BookingBlock> = []
    @State private var resumesRequest = false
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

    private var stayDates: StayDates? {
        guard let start = selection.start, let end = selection.end, selection.nights > 0 else { return nil }
        return StayDates(startsOn: start.iso, endsOn: end.iso)
    }

    private var quote: Loadable<Quote> {
        guard let quoteReply, quoteReply.dates == stayDates else { return .loading }
        return quoteReply.quote.map { .ready($0) } ?? .failed
    }

    private var tooShort: String? {
        let required: Int
        switch quote {
        case .loading: return nil
        case .ready(let quote): required = quote.minimumNights
        case .failed: required = minimumNights
        }
        return StayLine.tooShort(nights: selection.nights, minimum: required)
    }

    private var isBookable: Bool {
        guard let start = selection.start, let end = selection.end, listing.price != nil else { return false }
        if case .loading = quote { return false }
        return tooShort == nil
            && start >= .today
            && !booked.contains { $0.overlaps(from: start, to: end) }
            && guests.seated <= (listing.maxGuests ?? guests.seated)
    }

    var body: some View {
        VStack(spacing: 0) {
            BGTopBar("Request to book", onBack: { dismiss() }, isClose: true)
                .padding(.horizontal, 16)
                .padding(.top, 16)
            ScrollView {
                VStack(spacing: BGSpace.control) {
                    stayCard
                    priceCard
                    requestCard
                }
                .padding(.horizontal, 16)
                .padding(.bottom, BGSpace.card)
            }
            .scrollIndicators(.hidden)
        }
        .background(BGColor.ground)
        .sheet(item: $editor) { editorSheet($0).presentationDragIndicator(.visible) }
        .signInNotice(isPresented: $asksSignIn)
        .sheet(isPresented: $needsBasics, onDismiss: resumeRequest) {
            AccountBasicsSheet(api: MemberAPI(client: client, session: session.provider)) {
                finish(.basics)
            }
        }
        .fullScreenCover(isPresented: $needsID, onDismiss: resumeRequest) {
            IDVerificationView(api: MemberAPI(client: client, session: session.provider)) { verified in
                if verified { finish(.idCheck) }
            }
        }
        .task { await loadAvailability() }
        .errorToast(availabilityFailed ? "We could not check which dates are taken." : nil)
        .task(id: QuoteRequest(dates: stayDates, attempt: quoteAttempt)) { await loadQuote() }
    }

    private var stayCard: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            HStack(spacing: 14) {
                CoverThumb(url: listing.cardPhotoURLs.first, side: 88, radius: BGRadius.chip)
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
            changeable("Dates", value: selection.end == nil ? "Add dates" : selection.summary, label: "Change dates") {
                editor = .dates
            }
            changeable("Guests", value: guests.summary, label: "Change guests") { editor = .guests }
        }
        .foregroundStyle(BGColor.ink)
        .padding(BGSpace.control)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liftedCard(radius: BGRadius.card)
    }

    private var priceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Price details")
                .font(BGFont.sans(16, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            if let price = listing.price, selection.nights > 0 {
                switch quote {
                case .loading:
                    PriceSkeleton()
                case .ready(let quote):
                    totals(
                        quote.line,
                        stayCents: quote.listedStayCents,
                        discount: quote.discount,
                        totalCents: quote.totalCents
                    )
                case .failed:
                    let stayCents = price.nightlyCents * selection.nights
                    totals(
                        StayLine.text(nightlyCents: price.nightlyCents, stayCents: stayCents, nights: selection.nights),
                        stayCents: stayCents,
                        totalCents: stayCents
                    )
                }
                if let tooShort {
                    Text(tooShort)
                        .font(BGFont.sans(14, weight: .medium))
                        .foregroundStyle(BGColor.error)
                }
            } else {
                Text(minimumNights > 1 ? "Minimum \(minimumNights) nights" : "Add dates to see your total")
                    .font(BGFont.sans(14))
                    .foregroundStyle(BGColor.ink2)
            }
        }
        .foregroundStyle(BGColor.ink)
        .padding(BGSpace.control)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liftedCard(radius: BGRadius.card)
    }

    @ViewBuilder
    private func totals(
        _ title: String,
        stayCents: Int,
        discount: GuestDiscount? = nil,
        totalCents: Int
    ) -> some View {
        line(title, Money.format(cents: stayCents))
        if let discount {
            line(discount.line, discount.amount)
        }
        BGDivider()
        line("Total USD", Money.format(cents: totalCents), weight: .semibold)
    }

    private var requestCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isRequested ? "Requested" : "Your request")
                .font(BGFont.sans(16, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Text(isRequested
                ? "\(listing.title) is waiting on your host. Find it in Trips."
                : "Your host confirms your request, then you pay the host directly.")
                .font(BGFont.sans(13))
                .foregroundStyle(BGColor.ink2)
            if isRequested {
                BGButton("Back to stay", size: .md, fullWidth: true) { dismiss() }
            } else {
                BGButton("Request", size: .md, isLoading: isSending, fullWidth: true) {
                    if session.user == nil {
                        asksSignIn = true
                    } else {
                        finishedBlocks = []
                        Task { await sendRequest() }
                    }
                }
                .disabled(!isBookable || isSending)
            }
        }
        .foregroundStyle(BGColor.ink)
        .padding(BGSpace.control)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liftedCard(radius: BGRadius.card)
        .sensoryFeedback(trigger: isRequested) { _, requested in requested ? .success : nil }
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
                Text("Max \(listing.maxGuests ?? 16) guests, not counting infants.\(listing.allowsPets ? "" : " No pets.")")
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

    private func sendRequest() async {
        guard let dates = stayDates, !isSending else { return }
        isSending = true
        defer { isSending = false }
        let total: Int? = if case .ready(let quote) = quote { quote.totalCents } else { nil }
        let request = BookingRequest(
            listingId: listing.id,
            startsOn: dates.startsOn,
            endsOn: dates.endsOn,
            expectedTotalCents: total
        )
        do {
            try await client.requestBooking(request, token: await session.provider.token())
            isRequested = true
        } catch is CancellationError {
        } catch {
            guard let block = Trust.bookingBlock(in: error), !finishedBlocks.contains(block) else {
                BGErrorToast.show(APIError.reason(for: error))
                return
            }
            switch block {
            case .basics: needsBasics = true
            case .idCheck: needsID = true
            }
        }
    }

    private func finish(_ block: BookingBlock) {
        finishedBlocks.insert(block)
        resumesRequest = true
    }

    private func resumeRequest() {
        guard resumesRequest else { return }
        resumesRequest = false
        Task { await sendRequest() }
    }

    private func loadQuote() async {
        guard let dates = stayDates else { return }
        let found = try? await client.quote(listingID: listing.id, dates: dates, token: await session.provider.token())
        guard !Task.isCancelled else { return }
        quoteReply = QuoteReply(dates: dates, quote: found)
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
            if selection.start != nil {
                Text(selection.summary)
                    .font(BGFont.sans(14))
                    .foregroundStyle(BGColor.ink2)
            }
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
        .presentationDragIndicator(.visible)
    }
}
