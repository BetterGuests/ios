import BetterGuestsUI
import Foundation
import Observation
import SwiftUI

enum CheckoutEntry: Hashable {
    case checkout, photos

    private static let leavingPhases = ["check_in_open", "checked_in", "checked_out"]

    func allows(_ stay: TripStay, reviews: BookingReviews?) -> Bool {
        guard stay.role != "host" else { return false }
        if stay.phase == "completed" { return self == .photos || reviews?.canReview ?? true }
        return Self.leavingPhases.contains(stay.phase)
    }
}

enum CheckoutStep: String, Equatable {
    case locked, items, offer, coach, photos, sent, leave, review, done

    static let stages = ["Checklist", "Photos", "Check out", "Review"]

    var stage: Int? {
        switch self {
        case .items: 0
        case .offer, .coach, .photos: 1
        case .leave: 2
        case .review: 3
        case .locked, .sent, .done: nil
        }
    }

    static func opening(_ window: CheckoutWindow, photosSent: Int) -> CheckoutStep {
        if window == .notYet { return .locked }
        if window == .done { return .review }
        return photosSent > 0 ? .leave : .items
    }

    static func openingForPhotos(toSend: Int, canEarn: Bool, verified: Bool) -> CheckoutStep {
        if toSend == 0 { return .sent }
        if !verified { return .offer }
        return canEarn ? .coach : .sent
    }

    static func afterPhotos(_ entry: CheckoutEntry, window: CheckoutWindow) -> CheckoutStep {
        if entry == .checkout || window == .open { return .leave }
        return window == .done ? .review : .sent
    }
}

@MainActor
@Observable
final class CheckoutModel {
    private(set) var stay = Loadable<TripStay>.loading
    private(set) var cashback: TripCashback?
    private(set) var step = CheckoutStep.items
    var ticked: Set<Int> = []
    private(set) var queue: [TripCashback.Queued] = []
    private(set) var photoIndex = 0
    private(set) var isSending = false
    private(set) var cheer: String?
    private(set) var isLeaving = false
    private(set) var reviews: BookingReviews?
    private(set) var reviewsFailed = false
    private(set) var reviewSent = false
    private(set) var notice: String?
    private(set) var isTurnedAway = false

    let bookingID: String
    let entry: CheckoutEntry
    @ObservationIgnored let api: MemberAPI

    static let refreshInterval = Duration.seconds(30)
    private static let cheerDuration = Duration.milliseconds(2400)

    init(bookingID: String, api: MemberAPI, entry: CheckoutEntry = .checkout) {
        self.bookingID = bookingID
        self.entry = entry
        self.api = api
    }

    var loadedStay: TripStay? {
        if case .ready(let stay) = stay { return stay }
        return nil
    }

    var checklist: [String] {
        CheckoutList.items(loadedStay?.arrival?.checkoutInstructions ?? "")
    }

    var current: TripCashback.Queued? {
        queue.indices.contains(photoIndex) ? queue[photoIndex] : nil
    }

    var todo: [TripCashback.Queued] { cashback?.queue ?? [] }

    var canOffer: Bool {
        guard let cashback else { return false }
        return !cashback.queue.isEmpty && (cashback.canEarn || !cashback.verified)
    }

    var hasReviewed: Bool { reviewSent || reviews?.mine != nil }

    func window(now: Date = .now) -> CheckoutWindow {
        loadedStay.map { CheckoutWindow(stay: $0, isGuest: true, now: now) } ?? .none
    }

    func isCheckedOut(now: Date = .now) -> Bool {
        window(now: now) == .done
    }

    func skippingPhotosCloses(now: Date = .now) -> Bool {
        entry == .photos && window(now: now) != .open
    }

    func load(now: Date = .now) async {
        do {
            guard let found = try await api.stay(bookingID: bookingID) else {
                stay = .failed
                return
            }
            var reviewed: BookingReviews?
            if entry == .checkout, found.phase == "completed" {
                reviewed = try? await api.bookingReviews(bookingID: bookingID)
            }
            guard entry.allows(found, reviews: reviewed) else {
                isTurnedAway = true
                return
            }
            cashback = try? await api.cashback(bookingID: bookingID)
            switch entry {
            case .checkout:
                step = .opening(
                    CheckoutWindow(stay: found, isGuest: true, now: now),
                    photosSent: cashback?.sent.sent ?? 0
                )
            case .photos:
                guard let cashback else {
                    stay = .failed
                    return
                }
                queue = cashback.queue
                photoIndex = 0
                step = .openingForPhotos(toSend: queue.count, canEarn: cashback.canEarn, verified: cashback.verified)
            }
            stay = .ready(found)
        } catch is CancellationError {
        } catch {
            stay = .failed
        }
    }

    func retry() async {
        stay = .loading
        await load()
    }

    func tick(_ index: Int) {
        ticked.formSymmetricDifference([index])
    }

    func go(_ next: CheckoutStep) {
        step = next
    }

    func afterChecklist() {
        step = canOffer ? .offer : .leave
    }

    func startPhotos(now: Date = .now) {
        queue = todo
        photoIndex = 0
        if queue.isEmpty {
            finishPhotos(now: now)
        } else {
            step = .coach
        }
    }

    func skipPhotos(now: Date = .now) -> Bool {
        if skippingPhotosCloses(now: now) { return true }
        step = .leave
        return false
    }

    func skipPhoto(now: Date = .now) {
        if photoIndex + 1 < queue.count {
            photoIndex += 1
        } else {
            finishPhotos(now: now)
        }
    }

    private func finishPhotos(now: Date) {
        step = .afterPhotos(entry, window: window(now: now))
    }

    func use(_ jpeg: Data, now: Date = .now) async {
        guard let item = current, !isSending else { return }
        isSending = true
        defer { isSending = false }
        do {
            try await api.submitPhoto(jpeg, bookingID: bookingID, taskKey: item.task.key)
        } catch is CancellationError {
            return
        } catch {
            BGErrorToast.show(TripPhoto.describe(error))
            return
        }
        if api.isSample {
            cashback = cashback?.marking(taskKey: item.task.key, status: "checking")
        } else {
            await refreshCashback()
        }
        if let finished = cashback?.bundles.first(where: { $0.key == item.bundleKey }), finished.isOnTrack {
            show(cheer: "\(item.bundleLabel) done · +\(Money.format(cents: item.bundleAmountCents)) on track")
        }
        skipPhoto(now: now)
    }

    func refreshCashback() async {
        guard !api.isSample, let latest = try? await api.cashback(bookingID: bookingID) else { return }
        cashback = latest
    }

    func checkOut() async {
        guard !isLeaving, let current = loadedStay else { return }
        if isCheckedOut() {
            step = .review
            return
        }
        isLeaving = true
        defer { isLeaving = false }
        do {
            if let moved = try await api.leave(bookingID: bookingID, phase: current.phase) { stay = .ready(moved) }
            notice = TripNotice.checkedOut
            step = .review
        } catch is CancellationError {
        } catch {
            BGErrorToast.show(APIError.reason(for: error))
        }
    }

    func loadReviews() async {
        reviewsFailed = false
        reviews = nil
        do {
            guard let found = try await api.bookingReviews(bookingID: bookingID) else {
                reviewsFailed = true
                return
            }
            reviews = found
            if found.mine != nil { step = .done }
        } catch is CancellationError {
        } catch {
            reviewsFailed = true
            BGErrorToast.show("Your review didn’t load. Check your connection.")
        }
    }

    func send(_ review: ReviewSubmission) async -> Bool {
        do {
            try await api.createReview(review)
        } catch {
            BGErrorToast.show(APIError.reason(for: error))
            return false
        }
        reviewSent = true
        step = .done
        return true
    }

    private func show(cheer text: String) {
        cheer = text
        AccessibilityNotification.Announcement(text).post()
        Task {
            try? await Task.sleep(for: Self.cheerDuration)
            if cheer == text { cheer = nil }
        }
    }
}
