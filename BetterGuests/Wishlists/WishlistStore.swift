import BetterGuestsUI
import Foundation
import Observation

struct WishlistNotice: Identifiable {
    struct Action {
        let label: String
        let run: () -> Void
    }

    let id = UUID()
    let message: String
    var image: URL?
    var showsCheck = false
    var action: Action?
}

typealias WishlistUndo = () -> Void

@MainActor
@Observable
final class WishlistStore {
    enum Phase: Equatable {
        case signedOut, loading, ready, failed
    }

    private struct Pending: Identifiable {
        let id = UUID()
        let change: WishlistChange
    }

    static let noticeSeconds = 5.0

    private(set) var phase = Phase.signedOut
    private(set) var notice: WishlistNotice?
    var saving: Listing?

    private var confirmed: [Wishlist] = []
    private var pending: [Pending] = []

    @ObservationIgnored private var service: (any WishlistService)?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var queue: Task<Void, Never>?
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let makeID: () -> String
    @ObservationIgnored private let report: @MainActor (String) -> Void

    init(
        now: @escaping () -> Date = Date.init,
        makeID: @escaping () -> String = { UUID().uuidString.lowercased() },
        report: @escaping @MainActor (String) -> Void = { BGErrorToast.show($0) }
    ) {
        self.now = now
        self.makeID = makeID
        self.report = report
    }

    var lists: [Wishlist] {
        pending.reduce(confirmed) { $0.applying($1.change) }
    }

    func list(_ id: String) -> Wishlist? {
        lists.first { $0.id == id }
    }

    func isSaved(_ listingID: String) -> Bool {
        lists.contains { $0.contains(listingID) }
    }

    func isIn(_ listID: String, _ listingID: String) -> Bool {
        list(listID)?.contains(listingID) == true
    }

    func attach(_ service: (any WishlistService)?) {
        generation += 1
        queue = nil
        loadTask?.cancel()
        confirmed = []
        pending = []
        saving = nil
        self.service = service
        guard service != nil else {
            phase = .signedOut
            loadTask = nil
            return
        }
        phase = .loading
        loadTask = Task { await refresh() }
    }

    func refresh() async {
        guard let service else { return }
        let started = generation
        if phase != .ready { phase = .loading }
        do {
            let fetched = try await service.wishlists()
            guard started == generation else { return }
            confirmed = fetched
            phase = .ready
        } catch {
            guard started == generation, phase != .ready else { return }
            phase = .failed
        }
    }

    func ready() async -> Bool {
        await loadTask?.value
        if phase == .failed { await refresh() }
        return phase == .ready
    }

    func settled() async {
        await queue?.value
    }

    func createList(named raw: String) -> Wishlist? {
        let name = WishlistRules.cleanName(raw)
        guard !name.isEmpty else { return nil }
        guard lists.count < WishlistRules.listsMax else {
            report(WishlistCopy.listLimit)
            return nil
        }
        let list = Wishlist(id: makeID(), name: name, createdAt: timestamp(), stays: [])
        commit(.create(list))
        return list
    }

    @discardableResult
    func add(_ listingID: String, to listID: String) -> Bool {
        guard let list = list(listID) else {
            report(WishlistCopy.listGone)
            return false
        }
        if list.contains(listingID) { return true }
        guard list.stays.count < WishlistRules.staysMax else {
            report(WishlistCopy.listFull)
            return false
        }
        commit(.add(listID: listID, stay: SavedStay(listingId: listingID, savedAt: timestamp())))
        return true
    }

    func remove(_ listingID: String, from listID: String) -> WishlistUndo {
        guard let list = list(listID), let index = list.stays.firstIndex(where: { $0.listingId == listingID }) else {
            return {}
        }
        let stay = list.stays[index]
        commit(.remove(listID: listID, listingID: listingID))
        return { [weak self] in self?.commit(.restoreStay(listID: listID, stay: stay, at: index)) }
    }

    func removeEverywhere(_ listingID: String) -> WishlistUndo {
        let spots: [(listID: String, stay: SavedStay, index: Int)] = lists.compactMap { list in
            guard let index = list.stays.firstIndex(where: { $0.listingId == listingID }) else { return nil }
            return (list.id, list.stays[index], index)
        }
        guard !spots.isEmpty else { return {} }
        commit(.removeEverywhere(listingID: listingID))
        return { [weak self] in
            for spot in spots { self?.commit(.restoreStay(listID: spot.listID, stay: spot.stay, at: spot.index)) }
        }
    }

    @discardableResult
    func rename(_ listID: String, to raw: String) -> Bool {
        let name = WishlistRules.cleanName(raw)
        guard !name.isEmpty, list(listID) != nil else { return false }
        commit(.rename(id: listID, name: name))
        return true
    }

    func delete(_ listID: String) -> WishlistUndo {
        guard let index = lists.firstIndex(where: { $0.id == listID }) else { return {} }
        let list = lists[index]
        commit(.delete(id: listID))
        return { [weak self] in self?.commit(.restoreList(list, at: index)) }
    }

    func toggleSave(_ listing: Listing, signedIn: Bool, askSignIn: () -> Void) {
        guard signedIn else {
            askSignIn()
            return
        }
        Task {
            guard await ready() else {
                report(WishlistCopy.notLoaded)
                return
            }
            if isSaved(listing.id) {
                let undo = removeEverywhere(listing.id)
                show(WishlistNotice(
                    message: "Removed from your wishlists",
                    image: listing.cardPhotoURLs.first,
                    action: .init(label: "Undo", run: undo)
                ))
            } else {
                saving = listing
            }
        }
    }

    func choose(_ list: Wishlist, for listing: Listing, viewWishlists: @escaping () -> Void) -> Bool {
        if list.contains(listing.id) {
            let undo = remove(listing.id, from: list.id)
            show(WishlistNotice(
                message: "Removed from \(list.name)",
                image: listing.cardPhotoURLs.first,
                action: .init(label: "Undo", run: undo)
            ))
            return false
        }
        guard add(listing.id, to: list.id) else { return false }
        announceSaved(to: list.name, listing: listing, viewWishlists: viewWishlists)
        return true
    }

    func createAndSave(named raw: String, for listing: Listing, viewWishlists: @escaping () -> Void) -> Bool {
        guard !WishlistRules.cleanName(raw).isEmpty else {
            report(WishlistCopy.nameMissing)
            return false
        }
        guard let list = createList(named: raw), add(listing.id, to: list.id) else { return false }
        announceSaved(to: list.name, listing: listing, viewWishlists: viewWishlists)
        return true
    }

    func show(_ notice: WishlistNotice) {
        self.notice = notice
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.noticeSeconds))
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }

    func dismissNotice() {
        noticeTask?.cancel()
        notice = nil
    }

    private func announceSaved(to name: String, listing: Listing, viewWishlists: @escaping () -> Void) {
        show(WishlistNotice(
            message: "Saved to \(name)",
            image: listing.cardPhotoURLs.first,
            showsCheck: true,
            action: .init(label: "View wishlist", run: viewWishlists)
        ))
    }

    private func timestamp() -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: now())
    }

    private func commit(_ change: WishlistChange) {
        let entry = Pending(change: change)
        pending.append(entry)
        let started = generation
        let previous = queue
        queue = Task { [weak self] in
            await previous?.value
            await self?.run(entry, generation: started)
        }
    }

    private func run(_ entry: Pending, generation started: Int) async {
        guard started == generation, let service else { return }
        do {
            try await service.send(entry.change)
            guard started == generation else { return }
            confirmed = confirmed.applying(entry.change)
        } catch {
            guard started == generation else { return }
            report(WishlistCopy.reason(for: error))
        }
        pending.removeAll { $0.id == entry.id }
    }
}
