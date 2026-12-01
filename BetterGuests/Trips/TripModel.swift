import BetterGuestsUI
import Foundation
import Observation

@MainActor
@Observable
final class TripModel {
    enum Busy: Equatable {
        case checkingIn, withdrawing
    }

    private(set) var booking: Booking
    private(set) var stay: TripStay?
    private(set) var reviews: BookingReviews?
    private(set) var cashback: TripCashback?
    private(set) var cancellation: CancellationOptions?
    private(set) var detailsFailed = false
    private(set) var cancellationFailed = false
    private(set) var isLoadingStay = true
    private(set) var busy: Busy?
    private(set) var isCancelling = false
    var notice: String?

    @ObservationIgnored let api: MemberAPI

    static let refreshInterval = Duration.seconds(60)
    private static let cashbackPhases = ["check_in_open", "checked_in", "checked_out", "completed"]

    init(booking: Booking, api: MemberAPI) {
        self.booking = booking
        self.api = api
    }

    var isAwaitingAnswer: Bool { booking.status == .requested || booking.status == .pending }
    var isCalledOff: Bool { booking.status == .declined || booking.status == .cancelled }

    func card(now: Date = .now) -> TripCardModel {
        TripCardModel(booking: booking, stay: stay, reviews: reviews, now: now)
    }

    func refresh() async {
        if !api.isSample, let fresh = try? await api.booking(id: booking.id) { booking = fresh }
        await loadDetails()
        await loadCancellation()
    }

    func loadDetails() async {
        defer { isLoadingStay = false }
        if isCalledOff {
            stay = nil
            reviews = nil
            cashback = nil
            detailsFailed = false
            return
        }
        do {
            let found = try await api.stay(bookingID: booking.id)
            stay = found
            detailsFailed = false
        } catch is CancellationError {
            return
        } catch {
            detailsFailed = booking.status == .confirmed || booking.status == .completed
        }
        let phase = stay?.phase ?? (booking.status == .completed ? "completed" : "")
        if phase == "completed" {
            do {
                reviews = try await api.bookingReviews(bookingID: booking.id)
            } catch is CancellationError {
                return
            } catch {
                detailsFailed = true
            }
        }
        if booking.isGuest, Self.cashbackPhases.contains(phase),
           let latest = try? await api.cashback(bookingID: booking.id) {
            cashback = latest
        }
    }

    func loadCancellation() async {
        guard !isAwaitingAnswer else { return }
        do {
            let latest = try await api.cancellation(bookingID: booking.id)
            if !api.isSample || cancellation == nil { cancellation = latest }
            cancellationFailed = false
        } catch is CancellationError {
        } catch {
            if cancellation == nil && !cancellationFailed {
                cancellationFailed = true
                BGErrorToast.show("Refund details didn’t load.")
            }
        }
    }

    func retryCancellation() async {
        cancellationFailed = false
        await loadCancellation()
    }

    func checkIn() async {
        guard busy == nil else { return }
        busy = .checkingIn
        defer { busy = nil }
        do {
            if let moved = try await api.move(.checkIn, bookingID: booking.id) { stay = moved }
            notice = TripNotice.checkedIn
            if !api.isSample { await loadDetails() }
        } catch is CancellationError {
        } catch {
            BGErrorToast.show(APIError.reason(for: error))
            await loadDetails()
        }
    }

    func withdraw() async {
        guard busy == nil else { return }
        busy = .withdrawing
        defer { busy = nil }
        do {
            booking = try await api.cancelRequest(booking)
            notice = TripNotice.requestCancelled
            await loadDetails()
        } catch is CancellationError {
        } catch {
            BGErrorToast.show(APIError.reason(for: error))
        }
    }

    @discardableResult
    func cancelStay() async -> Bool {
        guard !isCancelling, let terms = cancellation else { return false }
        isCancelling = true
        defer { isCancelling = false }
        do {
            let updated = try await api.cancelStay(bookingID: booking.id, terms: terms)
            cancellation = updated
            notice = updated.cancelledNotice
            if api.isSample {
                booking.status = .cancelled
                await loadDetails()
            } else {
                await refresh()
            }
            return true
        } catch is CancellationError {
        } catch {
            BGErrorToast.show(APIError.reason(for: error))
            await loadCancellation()
        }
        return false
    }

    @discardableResult
    func report(_ details: String) async -> Bool {
        guard !isCancelling, let terms = cancellation else { return false }
        isCancelling = true
        defer { isCancelling = false }
        do {
            cancellation = try await api.reportProblem(bookingID: booking.id, details: details, terms: terms)
            notice = TripNotice.reportSent
            return true
        } catch is CancellationError {
        } catch {
            BGErrorToast.show(APIError.reason(for: error))
        }
        return false
    }
}
