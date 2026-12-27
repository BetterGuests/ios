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

private struct CheckoutAsk: Equatable {
    let request: CheckoutQuoteRequest?
    let isSignedIn: Bool
    let attempt: Int
}

private struct CheckoutReply {
    let request: CheckoutQuoteRequest
    let result: Result<CheckoutQuote, CheckoutQuoteProblem>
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
    @State private var flow: ReserveFlow
    @State private var checkoutReply: CheckoutReply?
    @State private var checkoutAttempt = 0
    @State private var checkoutPage: CheckoutPage?
    @State private var isReserving = false
    @State private var opensCheckoutOnLoad = LaunchOptions.flag("reserve")
    @State private var needsBasics = false
    @State private var needsID = false
    @State private var finishedBlocks: Set<BookingBlock> = []
    @State private var resumesRequest = false
    @State private var blockedWhileReserving = false
    @State private var paid: PaidRequestModel?
    @State private var confirmsCancel = false
    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss

    init(listing: Listing, client: APIClient, dates: DateSelection = DateSelection(), guests: GuestCounts = GuestCounts()) {
        self.listing = listing
        self.client = client
        var party = guests
        party.adults = max(party.adults, 1)
        var flow = ReserveFlow()
        if dates.nights == 0 { flow.settle(with: nil) }
        _selection = State(initialValue: dates)
        _guests = State(initialValue: party)
        _flow = State(initialValue: flow)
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

    private var paysHere: Bool {
        guard case .ready(let quote) = quote else { return false }
        return quote.takesPayment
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

    private var stayFits: Bool {
        guard let start = selection.start, let end = selection.end else { return false }
        if case .loading = quote { return false }
        return tooShort == nil
            && start >= .today
            && !booked.contains { $0.overlaps(from: start, to: end) }
            && guests.seated <= (listing.maxGuests ?? guests.seated)
    }

    private var isBookable: Bool {
        listing.price != nil && stayFits
    }

    private var checkoutRequest: CheckoutQuoteRequest? {
        guard flow.mode == .reserve, let stayDates else { return nil }
        return CheckoutQuoteRequest(dates: stayDates, guests: guests)
    }

    private var checkout: Result<CheckoutQuote, CheckoutQuoteProblem>? {
        guard let checkoutReply, checkoutReply.request == checkoutRequest else { return nil }
        return checkoutReply.result
    }

    private var closedCheckout: Bool { flow.hasClosedCheckout(for: checkoutRequest) }

    private var canReserve: Bool {
        guard stayFits, !isReserving else { return false }
        guard session.user != nil else { return true }
        if case .success? = checkout { return true }
        return false
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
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
        .task(id: CheckoutAsk(request: checkoutRequest, isSignedIn: session.user != nil, attempt: checkoutAttempt)) {
            await loadCheckoutQuote()
        }
        .onChange(of: checkoutRequest) { _, request in flow.stayChanged(to: request) }
        .onChange(of: stayDates) { paid = nil }
        .sheet(item: $checkoutPage, onDismiss: { flow.checkoutClosed(for: checkoutRequest) }) { page in
            SecureCheckoutView(url: page.url)
                .ignoresSafeArea()
        }
        .sheet(item: Binding(get: { paid?.page }, set: { paid?.page = $0 }), onDismiss: checkPayment) { page in
            SecureCheckoutView(url: page.url)
                .ignoresSafeArea()
        }
    }

    @ViewBuilder
    private var topBar: some View {
        switch flow.mode {
        case .deciding:
            BGTopBar(onBack: { dismiss() }, isClose: true) {
                SkeletonText(width: 150, line: 30)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Loading"))
            }
        case .request:
            BGTopBar("Request to book", onBack: { dismiss() }, isClose: true)
        case .reserve:
            BGTopBar("Reserve", onBack: { dismiss() }, isClose: true)
        }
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
            if flow.mode == .reserve {
                checkoutPrice
            } else if let price = listing.price, selection.nights > 0 {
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
                tooShortNote
            } else {
                addDatesNote
            }
        }
        .foregroundStyle(BGColor.ink)
        .padding(BGSpace.control)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liftedCard(radius: BGRadius.card)
    }

    @ViewBuilder
    private var checkoutPrice: some View {
        if stayDates == nil {
            addDatesNote
        } else if session.user == nil {
            note("Sign in to see the full price, with fees and taxes.")
        } else {
            switch checkout {
            case nil:
                PriceSkeleton()
            case .success(let quote)?:
                ForEach(Array(quote.lines.enumerated()), id: \.offset) { _, item in
                    line(item.label, item.amount(currency: quote.currency))
                }
                BGDivider()
                line(quote.totalLabel, quote.total, weight: .semibold)
            case .failure(let problem)?:
                if let message = problem.message { note(message) }
                if problem.canRetry {
                    BGButton("Try again", variant: .secondary, size: .sm) { retryCheckoutQuote() }
                }
                if problem == .taken {
                    BGButton("Change dates", variant: .secondary, size: .sm) { editor = .dates }
                }
            }
            tooShortNote
        }
    }

    @ViewBuilder
    private var tooShortNote: some View {
        if let tooShort {
            Text(tooShort)
                .font(BGFont.sans(14, weight: .medium))
                .foregroundStyle(BGColor.error)
        }
    }

    private var addDatesNote: some View {
        note(minimumNights > 1 ? "Minimum \(minimumNights) nights" : "Add dates to see your total")
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(BGFont.sans(14))
            .foregroundStyle(BGColor.ink2)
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
            switch flow.mode {
            case .deciding: decidingContent
            case .request: requestContent
            case .reserve: reserveContent
            }
        }
        .foregroundStyle(BGColor.ink)
        .padding(BGSpace.control)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liftedCard(radius: BGRadius.card)
        .sensoryFeedback(trigger: isRequested) { _, requested in requested ? .success : nil }
        .sensoryFeedback(trigger: checkoutPage) { _, page in page == nil ? nil : .selection }
        .sensoryFeedback(trigger: paid?.booking?.status) { _, status in status == .requested ? .success : nil }
    }

    @ViewBuilder
    private var requestContent: some View {
        if let paid {
            paidContent(paid)
        } else {
            newRequestContent
        }
    }

    @ViewBuilder
    private var newRequestContent: some View {
        cardHeading(isRequested ? "Requested" : "Your request")
        if isRequested {
            cardCopy("\(listing.title) is waiting on your host. Find it in Trips.")
            BGButton("Back to stay", size: .md, fullWidth: true) { dismiss() }
        } else {
            ForEach(PaidPlace.requestCopy(paysHere: paysHere), id: \.self) { cardCopy($0) }
            BGButton(
                LocalizedStringKey(PaidPlace.requestLabel(paysHere: paysHere)),
                size: .md,
                isLoading: isSending,
                fullWidth: true
            ) {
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

    @ViewBuilder
    private func paidContent(_ model: PaidRequestModel) -> some View {
        if let booking = model.booking, let card = model.card {
            cardHeading(card.headline)
            if !card.note.isEmpty { cardCopy(card.note) }
            if card.action == .pay {
                BGButton(
                    LocalizedStringKey("Continue to pay \(Money.format(cents: booking.totalCents))"),
                    size: .md,
                    isLoading: model.isBusy,
                    fullWidth: true
                ) {
                    Task { await model.pay() }
                }
            }
            if card.action == .rebook {
                BGButton("Try other dates", size: .md, fullWidth: true) {
                    paid = nil
                    editor = .dates
                    Task { await loadAvailability() }
                }
            }
            BGButton("Back to stay", variant: .secondary, size: .md, fullWidth: true) { dismiss() }
            if card.canWithdraw {
                BGButton("Cancel request", variant: .danger, size: .md, fullWidth: true) {
                    Transaction.still { confirmsCancel = true }
                }
                .disabled(model.isBusy)
                .modifier(PlainConfirmation(
                    isPresented: $confirmsCancel,
                    title: "Cancel this request?",
                    message: "Your dates will be released.",
                    confirmLabel: "Cancel request",
                    cancelLabel: "Keep request"
                ) {
                    Transaction.still { confirmsCancel = false }
                    Task { await model.withdraw() }
                })
            }
        } else if model.checkFailed {
            cardHeading("Your request")
            cardCopy("We could not check your booking. Try again.")
            BGButton("Check again", size: .md, isLoading: model.isBusy, fullWidth: true) { checkPayment() }
            BGButton("Back to stay", variant: .secondary, size: .md, fullWidth: true) { dismiss() }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                SkeletonText(width: 130, line: 20)
                SkeletonText(width: 250, line: 17)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Loading"))
            BGButton("Back to stay", variant: .secondary, size: .md, fullWidth: true) { dismiss() }
        }
    }

    @ViewBuilder
    private var decidingContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            SkeletonText(width: 130, line: 20)
            SkeletonText(width: 250, line: 17)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Loading"))
        BGButton("Book", size: .md, isLoading: true, fullWidth: true) {}
            .disabled(true)
    }

    @ViewBuilder
    private var reserveContent: some View {
        cardHeading(closedCheckout ? "What happens next" : "Your reservation")
        cardCopy(closedCheckout
            ? "If you paid, your host sends your confirmation by email. If you did not finish, open checkout again."
            : "You pay on your host’s secure checkout, not in Better Guests.")
        if closedCheckout {
            BGButton("Open checkout again", size: .md, isLoading: isReserving, fullWidth: true) { startReserving() }
                .disabled(!canReserve)
            BGButton("Back to stay", variant: .secondary, size: .md, fullWidth: true) { dismiss() }
        } else {
            BGButton("Reserve", size: .md, isLoading: isReserving, fullWidth: true) { startReserving() }
                .disabled(!canReserve)
        }
    }

    private func cardHeading(_ text: String) -> some View {
        Text(text)
            .font(BGFont.sans(16, weight: .semibold))
            .accessibilityAddTraits(.isHeader)
    }

    private func cardCopy(_ text: String) -> some View {
        Text(text)
            .font(BGFont.sans(13))
            .foregroundStyle(BGColor.ink2)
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(title), \(value)"))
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
        let quoted: Quote? = if case .ready(let quote) = quote { quote } else { nil }
        let request = BookingRequest(listingId: listing.id, dates: dates, quote: quoted)
        let takesPayment = request.canTakePayment == true
        do {
            let created = try await client.requestBooking(request, token: await session.provider.token())
            if let created, let link = created.checkoutUrl, !link.isEmpty {
                await openPayment(bookingID: created.id, link: link)
            } else {
                isRequested = true
            }
        } catch is CancellationError {
        } catch {
            if let message = PaidPlace.staleQuoteMessage(for: error, paysHere: takesPayment) {
                await loadQuote()
                BGErrorToast.show(message)
                return
            }
            guard let block = Trust.bookingBlock(in: error), !finishedBlocks.contains(block) else {
                BGErrorToast.show(APIError.reason(for: error))
                return
            }
            askToFinish(block, reserving: false)
        }
    }

    private func openPayment(bookingID: String, link: String) async {
        let model = PaidRequestModel(bookingID: bookingID, api: MemberAPI(client: client, session: session.provider))
        let opened = model.open(link)
        paid = model
        guard !opened else { return }
        BGErrorToast.show(StripeCheckout.refusedMessage)
        await model.check()
    }

    private func checkPayment() {
        Task { await paid?.check() }
    }

    private func finish(_ block: BookingBlock) {
        finishedBlocks.insert(block)
        resumesRequest = true
    }

    private func resumeRequest() {
        let reserving = blockedWhileReserving
        blockedWhileReserving = false
        guard resumesRequest else { return }
        resumesRequest = false
        Task {
            if reserving {
                await reserve()
            } else {
                await sendRequest()
            }
        }
    }

    private func loadQuote() async {
        guard let dates = stayDates else {
            flow.settle(with: nil)
            return
        }
        let found = try? await client.quote(listingID: listing.id, dates: dates, token: await session.provider.token())
        guard !Task.isCancelled else { return }
        quoteReply = QuoteReply(dates: dates, quote: found)
        flow.settle(with: found)
    }

    private func startReserving() {
        Task { await reserve() }
    }

    private func reserve() async {
        guard session.user != nil else {
            asksSignIn = true
            return
        }
        guard let request = checkoutRequest, !isReserving else { return }
        isReserving = true
        defer { isReserving = false }
        do {
            let quote = try await client.checkoutQuote(
                listingID: listing.id,
                request: request.reserving(),
                token: await session.provider.token()
            )
            guard request == checkoutRequest else { return }
            checkoutReply = CheckoutReply(request: request, result: .success(quote))
            guard let url = quote.checkoutURL else {
                BGErrorToast.show("This checkout link is not secure, so we did not open it.")
                return
            }
            checkoutPage = CheckoutPage(url: url)
        } catch is CancellationError {
        } catch {
            if let block = Trust.bookingBlock(in: error), !finishedBlocks.contains(block) {
                askToFinish(block, reserving: true)
                return
            }
            await reserveRefused(CheckoutQuoteProblem(error), for: request)
        }
    }

    private func askToFinish(_ block: BookingBlock, reserving: Bool) {
        blockedWhileReserving = reserving
        switch block {
        case .basics: needsBasics = true
        case .idCheck: needsID = true
        }
    }

    private func reserveRefused(_ problem: CheckoutQuoteProblem, for request: CheckoutQuoteRequest) async {
        switch problem {
        case .closed:
            flow.fallBackToRequest()
        case .taken:
            checkoutReply = CheckoutReply(request: request, result: .failure(.taken))
            BGErrorToast.show(CheckoutQuoteProblem.takenMessage)
            await loadAvailability()
        case .failed(let reason, _):
            BGErrorToast.show(reason)
        }
    }

    private func retryCheckoutQuote() {
        checkoutReply = nil
        checkoutAttempt += 1
    }

    private func loadCheckoutQuote() async {
        guard let request = checkoutRequest, session.user != nil else { return }
        if checkoutReply != nil {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
        }
        let result: Result<CheckoutQuote, CheckoutQuoteProblem>
        do {
            let quote = try await client.checkoutQuote(
                listingID: listing.id,
                request: request,
                token: await session.provider.token()
            )
            result = .success(quote)
        } catch is CancellationError {
            return
        } catch {
            result = .failure(CheckoutQuoteProblem(error))
        }
        guard !Task.isCancelled else { return }
        if case .failure(.closed) = result {
            flow.fallBackToRequest()
            return
        }
        checkoutReply = CheckoutReply(request: request, result: result)
        if case .failure(.taken) = result { await loadAvailability() }
        if case .success = result, opensCheckoutOnLoad {
            opensCheckoutOnLoad = false
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await reserve()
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
