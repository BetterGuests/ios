import BetterGuestsUI
import Foundation
import Observation
import SwiftUI

enum CheckoutStep: String, Equatable {
    case locked, items, leave, review, done

    static let stages = ["Checklist", "Check out", "Review"]

    var stage: Int? {
        switch self {
        case .items: 0
        case .leave: 1
        case .review: 2
        case .locked, .done: nil
        }
    }

    static func opening(_ window: CheckoutWindow) -> CheckoutStep {
        switch window {
        case .notYet: .locked
        case .done: .review
        default: .items
        }
    }
}

@MainActor
@Observable
final class CheckoutModel {
    private(set) var stay = Loadable<TripStay>.loading
    private(set) var step = CheckoutStep.items
    var ticked: Set<Int> = []
    private(set) var isLeaving = false
    private(set) var reviews: BookingReviews?
    private(set) var reviewsFailed = false
    private(set) var reviewSent = false
    private(set) var notice: String?
    private(set) var isTurnedAway = false

    let bookingID: String
    private static let leavingPhases = ["check_in_open", "checked_in", "checked_out"]
    @ObservationIgnored let api: MemberAPI

    init(bookingID: String, api: MemberAPI) {
        self.bookingID = bookingID
        self.api = api
    }

    var loadedStay: TripStay? {
        if case .ready(let stay) = stay { return stay }
        return nil
    }

    var checklist: [String] {
        CheckoutList.items(loadedStay?.arrival?.checkoutInstructions ?? "")
    }

    var hasReviewed: Bool { reviewSent || reviews?.mine != nil }

    func window(now: Date = .now) -> CheckoutWindow {
        loadedStay.map { CheckoutWindow(stay: $0, isGuest: true, now: now) } ?? .none
    }

    func isCheckedOut(now: Date = .now) -> Bool {
        window(now: now) == .done
    }

    static func allows(_ stay: TripStay, reviews: BookingReviews?) -> Bool {
        guard stay.role != "host" else { return false }
        if stay.phase == "completed" { return reviews?.canReview ?? true }
        return leavingPhases.contains(stay.phase)
    }

    func load(now: Date = .now) async {
        do {
            guard let found = try await api.stay(bookingID: bookingID) else {
                stay = .failed
                return
            }
            var reviewed: BookingReviews?
            if found.phase == "completed" {
                reviewed = try? await api.bookingReviews(bookingID: bookingID)
            }
            guard Self.allows(found, reviews: reviewed) else {
                isTurnedAway = true
                return
            }
            step = .opening(CheckoutWindow(stay: found, isGuest: true, now: now))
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
        step = .leave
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
}
