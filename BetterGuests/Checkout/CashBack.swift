import Foundation

struct TripCashback: Decodable, Equatable, Sendable {
    struct Task: Decodable, Equatable, Identifiable, Sendable {
        let key: String
        let label: String
        var hint: String? = nil
        var status: String
        var note: String? = nil
        var shareCents: Int? = nil
        var instructions: String? = nil
        var exampleUrl: String? = nil

        var id: String { key }
        var isTodo: Bool { !["checking", "approved", "rejected", "retake"].contains(status) }
        var isOnTrack: Bool { status == "checking" || status == "approved" }
        var isRejected: Bool { status == "rejected" || status == "retake" }
    }

    struct Bundle: Decodable, Equatable, Identifiable, Sendable {
        let key: String
        let label: String
        let amountCents: Int
        var tasks: [Task]

        var id: String { key }
        var isOnTrack: Bool { tasks.allSatisfy(\.isOnTrack) }

        var line: String {
            if tasks.allSatisfy({ $0.status == "approved" }) { return "Accepted by your host" }
            if tasks.contains(where: \.isRejected) { return "Your host did not accept a photo" }
            return "\(tasks.filter { !$0.isTodo }.count) of \(tasks.count) sent"
        }

        var rejectionNotes: [String] {
            tasks.compactMap { task in
                guard task.isRejected, let note = task.note, !note.isEmpty else { return nil }
                return "\(task.label): \(note)"
            }
        }

        var onTrackCents: Int {
            guard !tasks.isEmpty else { return 0 }
            let onTrack = tasks.filter(\.isOnTrack)
            if tasks.allSatisfy({ $0.shareCents != nil }) {
                return onTrack.reduce(0) { $0 + ($1.shareCents ?? 0) }
            }
            return amountCents * onTrack.count / tasks.count
        }
    }

    struct Queued: Equatable, Identifiable, Sendable {
        let bundleKey: String
        let bundleLabel: String
        let bundleAmountCents: Int
        let task: Task

        var id: String { task.key }
    }

    enum PhotoWindow: Equatable {
        case before, open, closed
    }

    var verified: Bool
    var canEarn: Bool
    var earnedCents: Int
    var expectedCents: Int
    var capCents: Int
    var cleaningFeeCents: Int? = nil
    let photosOpenAt: String
    let photosCloseAt: String
    var settlementStatus: String? = nil
    var cashbackRefund: String? = nil
    var bundles: [Bundle]

    private static let capPercent = 25

    var hasCleaningFee: Bool { (cleaningFeeCents ?? 0) > 0 }
    var backName: String { hasCleaningFee ? "Cleaning fee back" : "Cash back" }
    var offeredCents: Int { bundles.reduce(0) { $0 + $1.amountCents } }
    var maximumCents: Int { min(offeredCents, capCents) }
    var isUndelivered: Bool { cashbackRefund == "pending" || cashbackRefund == "failed" }
    var refundFailed: Bool { cashbackRefund == "failed" }
    var isPaidOut: Bool { !isUndelivered && (earnedCents > 0 || settlementStatus == "settled") }

    var onTrackCents: Int {
        if hasCleaningFee { return expectedCents }
        return min(bundles.reduce(0) { $0 + $1.onTrackCents }, capCents)
    }

    var finalCents: Int { isPaidOut ? earnedCents : onTrackCents }

    var queue: [Queued] {
        bundles.flatMap { bundle in
            bundle.tasks.filter(\.isTodo).map {
                Queued(bundleKey: bundle.key, bundleLabel: bundle.label, bundleAmountCents: bundle.amountCents, task: $0)
            }
        }
    }

    var sent: (sent: Int, total: Int) {
        let tasks = bundles.flatMap(\.tasks)
        return (tasks.filter { !$0.isTodo }.count, tasks.count)
    }

    var isOnTrackApproved: Bool {
        let onTrack = bundles.flatMap(\.tasks).filter(\.isOnTrack)
        return !onTrack.isEmpty && onTrack.allSatisfy { $0.status == "approved" }
    }

    var capNote: String? {
        guard maximumCents < offeredCents else { return nil }
        return "Bundles add up to \(Money.format(cents: offeredCents)). For this stay you can get \(Money.format(cents: maximumCents)) back, \(Self.capPercent)% of what you pay."
    }

    func photoWindow(now: Date = .now) -> PhotoWindow {
        if let opens = Dates.instant(photosOpenAt), now < opens { return .before }
        guard let closes = Dates.instant(photosCloseAt) else { return .closed }
        return now < closes ? .open : .closed
    }

    func photosNote(now: Date = .now) -> String? {
        switch photoWindow(now: now) {
        case .before: "Photos open \(Dates.shortMoment(photosOpenAt))."
        case .closed: "The photo window for this stay has closed."
        case .open: queue.isEmpty ? nil : "Send the rest by \(Dates.shortMoment(photosCloseAt))."
        }
    }

    var deliveryLine: String {
        if refundFailed {
            return "Your \(backName.lowercased()) did not reach your card. Our team has to send it another way."
        }
        if cashbackRefund == "pending" && settlementStatus == "settled" {
            return "Your \(backName.lowercased()) is being sent to your card."
        }
        return isPaidOut
            ? "Sent to your card."
            : "Back on your card after your host’s 72-hour photo review."
    }

    func headline(cents: Int) -> String {
        let amount = Money.format(cents: cents)
        if refundFailed { return "\(amount) did not reach your card." }
        if isPaidOut { return "\(amount) back." }
        if isOnTrackApproved || cashbackRefund == "pending" { return "\(amount) on the way." }
        return "\(amount) waiting on your host."
    }

    func marking(taskKey: String, status: String) -> TripCashback {
        var copy = self
        for bundle in copy.bundles.indices {
            for task in copy.bundles[bundle].tasks.indices where copy.bundles[bundle].tasks[task].key == taskKey {
                copy.bundles[bundle].tasks[task].status = status
            }
        }
        copy.expectedCents = min(copy.bundles.reduce(0) { $0 + $1.onTrackCents }, copy.capCents)
        return copy
    }
}

enum CheckoutList {
    static let defaults = [
        "Pack your things. Check drawers, chargers and the shower.",
        "Close the windows and turn off the lights.",
        "Lock up and leave the keys where your host asked.",
    ]

    private static let maximumItems = 6
    private static let maximumLength = 90

    static func items(_ instructions: String) -> [String] {
        let lines = instructions
            .split(whereSeparator: \.isNewline)
            .map { $0.replacing(/^\s*(?:[-*•·]|\d+[.)])\s*/, with: "").trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let pieces = lines.count > 1 ? lines : sentences(lines.first ?? "")
        let items = pieces
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.count > 1 }
            .map { piece in
                piece.count > maximumLength
                    ? "\(piece.prefix(maximumLength - 1).trimmingCharacters(in: .whitespaces))…"
                    : piece
            }
        return items.isEmpty ? defaults : Array(items.prefix(maximumItems))
    }

    private static func sentences(_ text: String) -> [String] {
        var pieces: [String] = []
        var current = ""
        var endedSentence = false
        for character in text {
            if character.isWhitespace {
                if ".!?".contains(current.last ?? " ") { endedSentence = true }
                current.append(character)
            } else {
                if endedSentence && character.isUppercase {
                    pieces.append(current)
                    current = ""
                }
                endedSentence = false
                current.append(character)
            }
        }
        pieces.append(current)
        return pieces
    }
}
