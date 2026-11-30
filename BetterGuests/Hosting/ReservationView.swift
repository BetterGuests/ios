import BetterGuestsUI
import SwiftUI

struct ReservationView: View {
    let booking: Booking
    let api: MemberAPI
    let message: () -> Void

    @State private var cashback: Loadable<HostCashback?> = .loading
    @State private var stay: TripStay?
    @State private var denying = LaunchOptions.flag("denying")
    @State private var reason = ""
    @State private var rejecting: String?
    @State private var note = ""
    @State private var noteError = false
    @State private var stub: String?
    @Environment(\.dismiss) private var dismiss

    private static let maximumReason = 500

    private var isRequest: Bool { booking.status == .requested }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: BGSpace.card) {
                    BGTopBar(isRequest ? "Booking request" : booking.guest, isHeading: true, onBack: { dismiss() })
                    guest
                    stayCard
                    moneyCard
                    if isRequest {
                        decide.id("decide")
                    } else {
                        BGButton("Message \(booking.guest)", variant: .secondary, fullWidth: true, action: message)
                        photos.id("photos")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)
            .task {
                await load()
                guard let anchor = LaunchOptions.string("scroll") else { return }
                try? await Task.sleep(for: .milliseconds(600))
                proxy.scrollTo(anchor, anchor: .bottom)
            }
        }
        .background(BGColor.ground)
        .solidStatusBar()
        .toolbar(.hidden, for: .navigationBar)
        .stubNotice($stub)
    }

    private var guest: some View {
        HStack(spacing: 14) {
            BGAvatar(name: booking.guest, size: isRequest ? .lg : .md)
            VStack(alignment: .leading, spacing: 4) {
                Text(booking.guest).font(BGFont.sans(19, weight: .medium))
                if booking.guestVerified == true {
                    Label("Verified guest", systemImage: "checkmark.seal")
                        .font(BGFont.sans(13, weight: .medium))
                        .foregroundStyle(BGColor.bubbleSent)
                }
                if !isRequest {
                    Text(booking.status.tripLabel).font(BGFont.sans(13)).foregroundStyle(BGColor.ink2)
                }
            }
        }
        .foregroundStyle(BGColor.ink)
    }

    private var stayCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text([booking.listingTitle, booking.place].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(BGFont.sans(15, weight: .medium))
            HStack(alignment: .top) {
                moment("Check-in", day: booking.startsOn, at: stay?.checkInAt)
                moment("Checkout", day: booking.endsOn, at: stay?.checkOutAt)
            }
        }
        .foregroundStyle(BGColor.ink)
        .padding(BGSpace.control)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liftedCard()
    }

    private func moment(_ label: String, day: String, at: String?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(BGFont.sans(13)).foregroundStyle(BGColor.ink2)
            Text(Dates.day(day)).font(BGFont.sans(16, weight: .semibold))
            if let stay, let at {
                Text(Dates.moment(at, timeZone: stay.timeZone))
                    .font(BGFont.sans(12))
                    .foregroundStyle(BGColor.ink2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var moneyCard: some View {
        let cleaning = booking.cleaningFeeCents ?? 0
        return VStack(spacing: 10) {
            line(
                "\(Money.format(cents: booking.nightlyPriceCents)) × \(booking.nights) \(booking.nights == 1 ? "night" : "nights")",
                Money.format(cents: booking.nightlyPriceCents * booking.nights)
            )
            if cleaning > 0 {
                line("Cleaning fee, refunded for chore photos you do not reject", Money.format(cents: cleaning))
            }
            BGDivider()
            line(totalLabel, Money.format(cents: booking.totalCents), weight: .semibold)
        }
        .foregroundStyle(BGColor.ink)
        .padding(BGSpace.control)
        .liftedCard()
    }

    private func line(_ title: String, _ value: String, weight: Font.Weight = .regular) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
            Spacer(minLength: 0)
            Text(value).monospacedDigit().fixedSize()
        }
        .font(BGFont.sans(14, weight: weight))
    }

    private var totalLabel: String {
        switch booking.paymentStatus {
        case "succeeded": return "Total paid"
        case "authorized": return "Total on hold"
        default: return "Total"
        }
    }

    private var answerNote: String {
        booking.paymentStatus == "authorized"
            ? "Answer within 12 hours, or by check-in if that is sooner. They are charged only if you approve."
            : "We are still confirming the hold on their card."
    }

    private var written: String { reason.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var decide: some View {
        VStack(spacing: 12) {
            if denying {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Why are you denying \(booking.guest)?")
                        .font(BGFont.sans(15, weight: .medium))
                    TextEditor(text: $reason)
                        .font(BGFont.sans(15))
                        .scrollContentBackground(.hidden)
                        .frame(height: 110)
                        .padding(10)
                        .background(BGColor.sunken, in: RoundedRectangle(cornerRadius: BGRadius.input, style: .continuous))
                        .accessibilityLabel(Text("Reason"))
                        .onChange(of: reason) {
                            if reason.count > Self.maximumReason { reason = String(reason.prefix(Self.maximumReason)) }
                        }
                    Text("\(booking.guest) will see this. Their card hold is released.")
                        .font(BGFont.sans(13))
                        .foregroundStyle(BGColor.ink2)
                }
                .foregroundStyle(BGColor.ink)
                HStack(spacing: 10) {
                    BGButton("Back", variant: .ghost, fullWidth: true) { denying = false }
                    BGButton("Deny request", variant: .deny, fullWidth: true) {
                        stub = "Denying is not connected yet. Nothing was sent to \(booking.guest)."
                    }
                    .disabled(written.isEmpty)
                }
            } else {
                Text(answerNote)
                    .font(BGFont.sans(14))
                    .foregroundStyle(BGColor.ink2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 10) {
                    BGButton("Deny", variant: .deny, fullWidth: true) { denying = true }
                    BGButton("Approve", variant: .approve, fullWidth: true) {
                        stub = "Approving is not connected yet. The request is unchanged."
                    }
                }
            }
            BGButton("Message \(booking.guest)", variant: .secondary, fullWidth: true, action: message)
        }
    }

    @ViewBuilder
    private var photos: some View {
        switch cashback {
        case .loading:
            BGSkeleton(height: 220, radius: 22)
        case .failed:
            StateMessage(title: "Chore photos did not load", message: "Check your connection and try again.", actionLabel: "Try again") {
                Task { await load() }
            }
        case .ready(let trip?) where !trip.bundles.isEmpty:
            photoReview(trip)
        case .ready:
            EmptyView()
        }
    }

    private func photoReview(_ trip: HostCashback) -> some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            Text("Chore photos")
                .font(BGFont.sans(19, weight: .medium))
                .accessibilityAddTraits(.isHeader)
            Text(lede(trip))
                .font(BGFont.sans(14))
                .foregroundStyle(BGColor.ink2)
            if trip.isReviewOpen {
                ForEach(trip.waiting, id: \.task.key) { item in
                    taskCard(item.task, bundle: item.bundle)
                }
            }
            HStack {
                Text("\(trip.moneyBackName) \(trip.isSettled ? "returned" : "on track")")
                Spacer()
                Text("\(Money.format(cents: trip.isSettled ? trip.earnedCents : trip.expectedCents)) of \(Money.format(cents: trip.capCents))")
                    .monospacedDigit()
            }
            .font(BGFont.sans(14, weight: .medium))
        }
        .foregroundStyle(BGColor.ink)
    }

    private func lede(_ trip: HostCashback) -> String {
        let deadline = Dates.moment(trip.settlesAt, timeZone: stay?.timeZone ?? TimeZone.current.identifier)
        if !trip.isReviewOpen { return "Review closed on \(deadline)." }
        if trip.waiting.isEmpty {
            let hasReviewed = trip.bundles.flatMap(\.tasks).contains { $0.status != "todo" }
            return hasReviewed ? "All photos reviewed." : "No photos sent yet."
        }
        let outcome = (trip.cleaningFeeCents ?? 0) > 0
            ? "share of the cleaning fee goes back to your guest."
            : "cash back comes out of your payout."
        return "Reject anything not done by \(deadline). After that, photos you have not rejected count and their \(outcome)"
    }

    private func taskCard(_ task: HostCashback.Task, bundle: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            BGColor.sunken
                .aspectRatio(4 / 3, contentMode: .fit)
                .overlay {
                    if let url = task.photoUrl.flatMap(ReservationView.photoURL) {
                        BGCardPhotos([url], isPageable: false)
                    } else {
                        Text("Photo preview is not available.")
                            .font(BGFont.sans(13))
                            .foregroundStyle(BGColor.ink3)
                    }
                }
                .clipped()
                .accessibilityLabel(Text("Guest photo of \(task.label.lowercased())"))
            VStack(alignment: .leading, spacing: 10) {
                Text(task.label).font(BGFont.sans(16, weight: .semibold))
                Text([bundle, task.hint ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(BGFont.sans(13))
                    .foregroundStyle(BGColor.ink2)
                if task.submissionId == nil {
                    Text("We cannot review this photo yet. Pull down to refresh and try again.")
                        .font(BGFont.sans(13))
                        .foregroundStyle(BGColor.error)
                } else if rejecting == task.key {
                    BGTextField(
                        "Why are you rejecting this photo?",
                        text: $note,
                        error: noteError ? "Tell your guest why." : nil
                    )
                    HStack(spacing: 10) {
                        BGButton("Reject photo", variant: .danger, size: .md) {
                            noteError = note.trimmingCharacters(in: .whitespaces).isEmpty
                            if !noteError { stub = "Rejecting photos is not connected yet. Nothing was sent." }
                        }
                        BGButton("Cancel", variant: .ghost, size: .sm) { rejecting = nil }
                    }
                } else {
                    HStack(spacing: 10) {
                        BGButton("Accept", size: .md) {
                            stub = "Accepting photos is not connected yet. Nothing was sent."
                        }
                        BGButton("Reject", variant: .danger, size: .md) {
                            rejecting = task.key
                            note = ""
                            noteError = false
                        }
                    }
                }
            }
            .padding(BGSpace.control)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .liftedCard()
    }

    private static func photoURL(_ value: String) -> URL? {
        if value.hasPrefix("http") { return URL(string: value) }
        return Bundle.main.url(forResource: value, withExtension: nil)
    }

    private func load() async {
        stay = try? await api.stay(bookingID: booking.id)
        guard !isRequest else { return }
        do {
            cashback = .ready(try await api.hostCashback(bookingID: booking.id))
        } catch is CancellationError {
        } catch {
            cashback = .failed
        }
    }
}
