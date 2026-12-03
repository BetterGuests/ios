import BetterGuestsUI
import SwiftUI

struct CheckoutView: View {
    @State private var model: CheckoutModel
    @State private var now = Date.now
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    private static let refreshInterval = Duration.seconds(30)

    init(bookingID: String, api: MemberAPI) {
        _model = State(initialValue: CheckoutModel(bookingID: bookingID, api: api))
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
        .safeAreaInset(edge: .bottom, spacing: 0) { dock }
        .background(BGColor.ground)
        .toolbar(.hidden, for: .navigationBar)
        .task {
            guard model.loadedStay == nil else { return }
            await model.load()
            applyLaunchStep()
        }
        .onChange(of: model.isTurnedAway) {
            if model.isTurnedAway { dismiss() }
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active { now = .now }
        }
        .task { await keepFresh() }
        .task(id: model.step) {
            if model.step == .review { await model.loadReviews() }
        }
    }

    private func applyLaunchStep() {
        guard let step = LaunchOptions.string("checkoutstep").flatMap(CheckoutStep.init(rawValue:)) else { return }
        model.go(step)
    }

    private func keepFresh() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: Self.refreshInterval)
            guard !Task.isCancelled else { return }
            now = .now
        }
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
            case .leave: leave
            case .review: review(stay)
            case .done: done
            }
        }
    }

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
    private var leave: some View {
        headline("Ready to check out?")
        lede("Your host is told you left.")
        card {
            row("Checklist", "\(model.ticked.count) of \(model.checklist.count)", divided: false)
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
        headline("All checked out.")
    }

    @ViewBuilder
    private var dock: some View {
        if case .ready = model.stay {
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
        case .locked:
            main("Back to your trip") { dismiss() }
        case .items:
            main(model.ticked.count == model.checklist.count ? "All done" : "Next") { model.afterChecklist() }
            Text("\(model.ticked.count) of \(model.checklist.count) done")
                .font(BGFont.sans(13))
                .foregroundStyle(BGColor.ink3)
        case .leave:
            BGButton(model.isCheckedOut(now: now) ? "Next" : "Check out", isLoading: model.isLeaving, fullWidth: true) {
                Task { await model.checkOut() }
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
