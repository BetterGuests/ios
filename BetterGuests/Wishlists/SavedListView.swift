import BetterGuestsUI
import SwiftUI

struct SavedListView: View {
    let listID: String
    let listing: (String) -> Listing?
    let openListing: (Listing) -> Void
    let explore: () -> Void

    @Environment(WishlistStore.self) private var store
    @Environment(GuestDiscountStore.self) private var discounts
    @Environment(\.dismiss) private var dismiss
    @State private var isRenaming = false
    @State private var confirmsDelete = false

    private static let gutter: CGFloat = 16

    private var list: Wishlist? { store.list(listID) }

    private var stays: [Listing] {
        (list?.listingIds ?? []).compactMap(listing)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BGSpace.card) {
                bar
                content
            }
            .padding(.horizontal, Self.gutter)
            .padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
        .background(BGColor.ground)
        .solidStatusBar()
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await store.refresh() }
        .task { await store.refresh() }
        .onChange(of: store.phase == .ready && list == nil) { _, isGone in
            if isGone { dismiss() }
        }
        .sheet(isPresented: $isRenaming) {
            WishlistNameSheet(title: "Rename wishlist", confirmLabel: "Save", initial: list?.name ?? "") {
                store.rename(listID, to: $0)
            }
        }
        .modifier(PlainConfirmation(
            isPresented: $confirmsDelete,
            title: "Delete wishlist?",
            message: "Saved stays are not deleted.",
            confirmLabel: "Delete",
            cancelLabel: "Cancel",
            onConfirm: deleteList
        ))
    }

    private var bar: some View {
        HStack(alignment: .top, spacing: 8) {
            BGTopBar(list?.name ?? "", isHeading: true, onBack: { dismiss() })
            if let list {
                ShareLink(item: shareText(list), subject: Text(list.name)) { tool("square.and.arrow.up") }
                    .buttonStyle(BGPressStyle())
                    .accessibilityLabel(Text("Share wishlist"))
                Menu {
                    Button { isRenaming = true } label: { Label("Rename", systemImage: "pencil") }
                    Button(role: .destructive) { confirmsDelete = true } label: { Label("Delete", systemImage: "trash") }
                } label: {
                    tool("ellipsis")
                }
                .accessibilityLabel(Text("Wishlist settings"))
            }
        }
    }

    private func tool(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(BGColor.ink)
            .frame(width: 44, height: 44)
            .background(BGColor.sunken, in: Circle())
    }

    @ViewBuilder
    private var content: some View {
        if list == nil {
            if store.phase == .failed {
                EmptyPanel(image: "camp-lantern.webp", title: "Wishlist didn’t load", message: "Check your connection.", actionLabel: "Try again") {
                    Task { await store.refresh() }
                }
            } else {
                loading
            }
        } else if stays.isEmpty {
            EmptyPanel(image: "house.webp", title: "Nothing saved here yet", actionLabel: "Find a stay", action: explore)
        } else {
            VStack(spacing: 36) {
                ForEach(stays) { stay in card(stay) }
            }
        }
    }

    private var loading: some View {
        VStack(spacing: 36) {
            BGListingCardSkeleton()
            BGListingCardSkeleton()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Loading wishlist"))
    }

    private func card(_ stay: Listing) -> some View {
        BGListingCard(
            style: .raised,
            title: stay.title,
            images: stay.cardPhotoURLs,
            meta: "\(stay.place) · \(stay.bedsLabel)",
            rating: stay.rating?.average,
            reviewCount: stay.rating?.count ?? 0,
            isNew: stay.isNew,
            price: stay.price.map { Money.format(cents: $0.nightlyCents) },
            discount: discounts.label(for: stay.id),
            badge: stay.badge,
            isFavorite: true,
            onFavoriteToggle: { unsave(stay) },
            action: { openListing(stay) }
        )
        .padding(.horizontal, 8)
    }

    private func unsave(_ stay: Listing) {
        guard let list else { return }
        let undo = store.remove(stay.id, from: list.id)
        store.show(WishlistNotice(
            message: "Removed from \(list.name)",
            image: stay.cardPhotoURLs.first,
            action: .init(label: "Undo", run: undo)
        ))
    }

    private func deleteList() {
        guard let list else { return }
        let image = stays.first?.cardPhotoURLs.first
        let undo = store.delete(list.id)
        store.show(WishlistNotice(message: "Deleted \(list.name)", image: image, action: .init(label: "Undo", run: undo)))
        Transaction.still { confirmsDelete = false }
    }

    private func shareText(_ list: Wishlist) -> String {
        let lines = stays.compactMap { stay in
            ShareLinkTarget.url(for: stay).map { "\(stay.title): \($0.absoluteString)" }
        }
        return ([list.name] + lines).joined(separator: "\n")
    }
}
