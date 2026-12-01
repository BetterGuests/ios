import BetterGuestsUI
import SwiftUI

struct CheckoutView: View {
    @State private var model: CheckoutModel
    @State private var now = Date.now
    @State private var rains = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    private static let tips: [(taskKey: String, title: String)] = [
        ("run_dishwasher", "Match the outline"),
        ("empty_fridge", "Turn the lights on"),
        ("lights_thermostat", "One photo each"),
    ]

    init(bookingID: String, api: MemberAPI, entry: CheckoutEntry = .checkout) {
        _model = State(initialValue: CheckoutModel(bookingID: bookingID, api: api, entry: entry))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    content
                }
                .foregroundStyle(BGColor.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }
            .id(model.step)
            .scrollDismissesKeyboard(.interactively)
        }
        .overlay(alignment: .bottom) { cheer }
        .safeAreaInset(edge: .bottom, spacing: 0) { dock }
        .background(BGColor.ground)
        .toolbar(.hidden, for: .navigationBar)
        .celebration(.moneyRain, when: rains)
        .task {
            guard model.loadedStay == nil else { return }
            await model.load()
            applyLaunchStep()
        }
        .onChange(of: model.isTurnedAway) {
            if model.isTurnedAway { dismiss() }
        }
        .onChange(of: scenePhase) {
            guard scenePhase == .active else { return }
            now = .now
            Task { await refresh() }
        }
        .task { await keepFresh() }
        .task(id: model.step) {
            if model.step == .review { await model.loadReviews() }
            rains = model.step == .done && (model.cashback?.finalCents ?? 0) > 0 && model.cashback?.refundFailed != true
        }
    }

    private func applyLaunchStep() {
        guard let step = LaunchOptions.string("checkoutstep").flatMap(CheckoutStep.init(rawValue:)) else { return }
        if step == .coach || step == .photos { model.startPhotos() }
        model.go(step)
    }

    private func keepFresh() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: CheckoutModel.refreshInterval)
            guard !Task.isCancelled else { return }
            now = .now
            await refresh()
        }
    }

    private func refresh() async {
        if !model.isSending { await model.refreshCashback() }
    }

    private var header: some View {
        VStack(spacing: 8) {
            BGTopBar(
                "",
                onBack: { dismiss() },
                isClose: true,
                actionLabel: model.loadedStay == nil ? nil : model.step.stage.map { CheckoutStep.stages[$0] }
            )
            .frame(height: 48)
            if model.loadedStay != nil, let stage = model.step.stage {
                HStack(spacing: 6) {
                    ForEach(Array(CheckoutStep.stages.enumerated()), id: \.offset) { index, _ in
                        Capsule()
                            .fill(index < stage ? BGColor.verified : index == stage ? BGColor.ink : BGColor.sunken)
                            .frame(height: 4)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Checkout steps, \(CheckoutStep.stages[stage])"))
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private var content: some View {
        switch model.stay {
        case .loading:
            BGSkeleton(width: 240, height: 36)
            BGSkeleton(height: 220, radius: BGRadius.card)
        case .failed:
            EmptyPanel(image: "camp-lantern.webp", title: "Checkout didn’t load", message: "Check your connection.", actionLabel: "Try again") {
                Task { await model.retry() }
            }
        case .ready(let stay):
            switch model.step {
            case .locked: locked(stay)
            case .items: items
            case .offer: offer
            case .coach: coach
            case .photos: photos
            case .sent: sent
            case .leave: leave
            case .review: review(stay)
            case .done: done
            }
        }
    }

    private var maximum: Int { model.cashback?.maximumCents ?? 0 }
    private var backName: String { model.cashback?.backName ?? "Cash back" }

    private func headline(_ text: String) -> some View {
        Text(text)
            .font(BGFont.sans(34, weight: .medium, relativeTo: .largeTitle))
            .tracking(-1.7)
            .padding(.top, 8)
            .accessibilityAddTraits(.isHeader)
    }

    private func eyebrow(_ text: String) -> some View {
        Text(text.uppercased())
            .font(BGFont.sans(13, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(BGColor.ink3)
    }

    private func lede(_ text: String) -> some View {
        Text(text).font(BGFont.sans(16)).foregroundStyle(BGColor.ink2)
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity)
            .liftedCard()
    }

    private func row(_ label: String, _ value: String, divided: Bool, tone: Color = BGColor.ink) -> some View {
        VStack(spacing: 0) {
            if divided { BGDivider() }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(label).foregroundStyle(BGColor.ink2)
                Spacer(minLength: 0)
                Text(value)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(tone)
                    .multilineTextAlignment(.trailing)
            }
            .font(BGFont.sans(15))
            .padding(.vertical, 14)
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private func locked(_ stay: TripStay) -> some View {
        eyebrow("Checkout")
        headline("Opens in \(CheckoutWindow.opensAt(stay).map { CheckoutWindow.timeUntil($0, now: now) } ?? "a while")")
        if let opens = CheckoutWindow.opensAt(stay) {
            lede("Unlocks \(Dates.moment(opens.formatted(.iso8601), timeZone: stay.timeZone)).")
        }
        card {
            row("Checkout", Dates.moment(stay.checkOutAt, timeZone: stay.timeZone), divided: false)
            if maximum > 0 {
                row("\(backName) you can earn", Money.format(cents: maximum), divided: true)
            }
        }
    }

    @ViewBuilder
    private var items: some View {
        headline("Before you go.")
        card {
            ForEach(Array(model.checklist.enumerated()), id: \.offset) { index, item in
                if index > 0 { BGDivider() }
                let isOn = model.ticked.contains(index)
                Button { model.tick(index) } label: {
                    HStack(spacing: 14) {
                        BGCheckMark(isChecked: isOn, size: 26)
                        Text(item)
                            .font(BGFont.sans(16))
                            .strikethrough(isOn)
                            .foregroundStyle(isOn ? BGColor.ink3 : BGColor.ink)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, 12)
                    .frame(minHeight: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(BGPressStyle())
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }

    @ViewBuilder
    private var offer: some View {
        if let cashback = model.cashback {
            eyebrow("Optional")
            headline("Get up to \(Money.format(cents: maximum)) back?")
            lede("Send \(model.todo.count) \(model.todo.count == 1 ? "photo" : "photos"). Money goes back to your card after your host checks them.")
            if cashback.hasCleaningFee {
                lede("Your host keeps the cleaning fee share for any chore without a photo.")
            }
            if let note = cashback.capNote { lede(note) }
            card {
                ForEach(Array(cashback.bundles.enumerated()), id: \.element.id) { index, bundle in
                    if index > 0 { BGDivider() }
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(bundle.label)
                        Spacer(minLength: 0)
                        Text("\(bundle.tasks.count) photos").font(BGFont.sans(13)).foregroundStyle(BGColor.ink3)
                        Text(Money.format(cents: bundle.amountCents))
                            .fontWeight(.semibold)
                            .monospacedDigit()
                            .foregroundStyle(BGColor.verifiedInk)
                    }
                    .font(BGFont.sans(16))
                    .padding(.vertical, 14)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    @ViewBuilder
    private var coach: some View {
        headline("Photo tips")
        ForEach(Self.tips, id: \.title) { tip in
            HStack(spacing: 16) {
                TaskOutline(taskKey: tip.taskKey)
                    .padding(6)
                    .frame(width: 72, height: 96)
                    .background(BGColor.sand, in: RoundedRectangle(cornerRadius: BGRadius.chip, style: .continuous))
                    .accessibilityHidden(true)
                Text(tip.title)
                    .font(BGFont.sans(17, weight: .semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .liftedCard(radius: BGRadius.chip)
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private var photos: some View {
        if let item = model.current {
            HStack {
                Text(item.bundleLabel).font(BGFont.sans(15, weight: .medium))
                Spacer()
                Text("\(model.photoIndex + 1) of \(model.queue.count)")
                    .font(BGFont.sans(13))
                    .monospacedDigit()
                    .foregroundStyle(BGColor.ink3)
            }
            PhotoCapture(task: item.task, isSending: model.isSending, skip: { model.skipPhoto() }) { data in
                Task { await model.use(data) }
            }
        }
    }

    @ViewBuilder
    private var cheer: some View {
        if model.step == .photos, let text = model.cheer {
            Text(text)
                .font(BGFont.sans(14, weight: .semibold))
                .foregroundStyle(BGColor.verifiedInk)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(BGColor.verifiedBg, in: Capsule())
                .shadow(color: .black.opacity(0.15), radius: 12, y: 6)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var sent: some View {
        if let cashback = model.cashback {
            headline(cashback.finalCents > 0 ? cashback.headline(cents: cashback.finalCents) : "Cash back photos")
            if cashback.finalCents > 0 { lede(cashback.deliveryLine) }
            if let note = cashback.photosNote(now: now) { lede(note) }
            card {
                ForEach(Array(cashback.bundles.enumerated()), id: \.element.id) { index, bundle in
                    if index > 0 { BGDivider() }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(bundle.label).font(BGFont.sans(16))
                            Spacer(minLength: 0)
                            Text(Money.format(cents: bundle.amountCents))
                                .font(BGFont.sans(16, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(BGColor.verifiedInk)
                        }
                        detail(bundle.line)
                        ForEach(bundle.rejectionNotes, id: \.self) { detail($0) }
                    }
                    .padding(.vertical, 14)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func detail(_ text: String) -> some View {
        Text(text).font(BGFont.sans(13)).foregroundStyle(BGColor.ink3)
    }

    @ViewBuilder
    private var leave: some View {
        headline("Ready to check out?")
        lede("Your host is told you left.")
        card {
            row("Checklist", "\(model.ticked.count) of \(model.checklist.count)", divided: false)
            if let cashback = model.cashback, !cashback.bundles.isEmpty {
                row("Photos sent", "\(cashback.sent.sent) of \(cashback.sent.total)", divided: true)
                row("\(cashback.backName) on track", Money.format(cents: cashback.onTrackCents), divided: true, tone: BGColor.verifiedInk)
            }
        }
    }

    @ViewBuilder
    private func review(_ stay: TripStay) -> some View {
        if let notice = model.notice { BGBanner(.info, message: notice) }
        if let reviews = model.reviews {
            switch reviews.state {
            case .open:
                ReviewStepsView(
                    bookingID: model.bookingID,
                    isGuest: true,
                    subjectName: reviews.subjectName,
                    placeName: reviews.listingTitle,
                    showsProgress: false,
                    send: model.send
                )
            case .closed:
                headline("Reviews are closed.")
                lede("The 14-day review window has passed.")
            case .written, .notYet:
                headline("Your review opens soon.")
                lede("Review from your trip within 14 days.")
            }
        } else if model.reviewsFailed {
            headline("Your review didn’t load.")
            lede("Check your connection.")
        } else {
            lede("Loading review…")
        }
    }

    @ViewBuilder
    private var done: some View {
        Image(systemName: "checkmark.seal")
            .font(.system(size: 52, weight: .ultraLight))
            .foregroundStyle(BGColor.verified)
            .padding(.top, 40)
            .accessibilityHidden(true)
        if let cashback = model.cashback, cashback.finalCents > 0 {
            headline(cashback.headline(cents: cashback.finalCents))
            lede(cashback.deliveryLine)
        } else {
            headline("All checked out.")
        }
    }

    @ViewBuilder
    private var dock: some View {
        if case .ready = model.stay, model.step != .photos {
            VStack(spacing: 10) { dockButtons }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(BGColor.ground)
        }
    }

    @ViewBuilder
    private var dockButtons: some View {
        switch model.step {
        case .locked, .sent:
            main("Back to your trip") { dismiss() }
        case .items:
            main(model.ticked.count == model.checklist.count ? "All done" : "Next") { model.afterChecklist() }
            Text("\(model.ticked.count) of \(model.checklist.count) done")
                .font(BGFont.sans(13))
                .foregroundStyle(BGColor.ink3)
        case .offer:
            if model.cashback?.verified == false {
                main("Verify your ID to earn") {
                    if let page = URL(string: "https://better-guests.com/verify") { openURL(page) }
                }
            } else {
                main("Take photos") { model.startPhotos() }
            }
            ghost(model.skippingPhotosCloses(now: now) ? "Not now" : "Skip to checkout") {
                if model.skipPhotos() { dismiss() }
            }
        case .coach:
            main("Open the camera") { model.go(.photos) }
        case .photos:
            EmptyView()
        case .leave:
            BGButton(model.isCheckedOut(now: now) ? "Next" : "Check out", isLoading: model.isLeaving, fullWidth: true) {
                Task { await model.checkOut() }
            }
            if !model.todo.isEmpty, model.cashback?.canEarn == true, !model.isCheckedOut(now: now) {
                ghost((model.cashback?.sent.sent ?? 0) > 0 ? "Finish the photos first" : "Take the photos first") {
                    model.startPhotos()
                }
            }
        case .review:
            if let reviews = model.reviews {
                switch reviews.state {
                case .open:
                    ghost("Review later") { model.go(.done) }
                case .closed:
                    main("Finish") { model.go(.done) }
                case .written, .notYet:
                    main("Try again") { Task { await model.loadReviews() } }
                    ghost("Skip for now") { model.go(.done) }
                }
            } else if model.reviewsFailed {
                main("Try again") { Task { await model.loadReviews() } }
                ghost("Skip for now") { model.go(.done) }
            }
        case .done:
            main("Back to your trip") { dismiss() }
        }
    }

    private func main(_ label: String, action: @escaping () -> Void) -> some View {
        BGButton(LocalizedStringKey(label), fullWidth: true, action: action)
    }

    private func ghost(_ label: String, action: @escaping () -> Void) -> some View {
        BGButton(LocalizedStringKey(label), variant: .ghost, size: .md, action: action)
    }
}
