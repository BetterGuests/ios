import BetterGuestsUI
import SwiftUI

struct WishlistsView: View {
    let photo: (String) -> URL?
    let open: (Wishlist) -> Void
    let explore: () -> Void

    @Environment(WishlistStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var isCreating = false
    @State private var renaming: Wishlist?
    @State private var doomed: Wishlist?

    private static let gutter: CGFloat = 16
    private static let columns = [GridItem(.flexible(), spacing: 16, alignment: .top), GridItem(.flexible(), spacing: 16, alignment: .top)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BGSpace.card) {
                BGTopBar("Wishlists", isHeading: true, onBack: { dismiss() })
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
        .sheet(isPresented: $isCreating) {
            WishlistNameSheet(title: "Create wishlist", confirmLabel: "Create") { store.createList(named: $0) != nil }
        }
        .sheet(item: $renaming) { list in
            WishlistNameSheet(title: "Rename wishlist", confirmLabel: "Save", initial: list.name) {
                store.rename(list.id, to: $0)
            }
        }
        .modifier(PlainConfirmation(
            isPresented: Binding(get: { doomed != nil }, set: { if !$0 { doomed = nil } }),
            title: "Delete wishlist?",
            message: "Saved stays are not deleted.",
            confirmLabel: "Delete",
            cancelLabel: "Cancel",
            onConfirm: deleteDoomed
        ))
    }

    @ViewBuilder
    private var content: some View {
        switch store.phase {
        case .signedOut, .loading:
            WishlistGridSkeleton()
        case .failed:
            EmptyPanel(image: "camp-lantern.webp", title: "Wishlists didn’t load", message: "Check your connection.", actionLabel: "Try again") {
                Task { await store.refresh() }
            }
        case .ready where store.lists.isEmpty:
            EmptyPanel(image: "oak-leaf.png", title: "No wishlists yet", actionLabel: "Find a stay", action: explore)
        case .ready:
            grid
        }
    }

    private var grid: some View {
        LazyVGrid(columns: Self.columns, spacing: 24) {
            ForEach(store.lists) { list in card(list) }
            createCard
        }
    }

    private func card(_ list: Wishlist) -> some View {
        Button { open(list) } label: {
            VStack(alignment: .leading, spacing: 8) {
                WishlistCoverView(photos: WishlistCover.photos(of: list, photo: photo))
                WishlistCaption(name: list.name, count: list.stays.count)
            }
        }
        .buttonStyle(BGPressStyle())
        .accessibilityLabel(Text("\(list.name), \(list.stays.count) saved"))
        .overlay(alignment: .topTrailing) { menu(list) }
    }

    private func menu(_ list: Wishlist) -> some View {
        Menu {
            Button { renaming = list } label: { Label("Rename", systemImage: "pencil") }
            Button(role: .destructive) { doomed = list } label: { Label("Delete", systemImage: "trash") }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(BGColor.ink)
                .frame(width: 36, height: 36)
                .background(BGColor.card, in: Circle())
                .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("\(list.name) options"))
        .padding(2)
    }

    private var createCard: some View {
        Button { isCreating = true } label: {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    VStack(spacing: 10) {
                        Image(systemName: "plus").font(.system(size: 28, weight: .light))
                        Text("Create wishlist").font(BGFont.sans(14, weight: .medium))
                    }
                    .foregroundStyle(BGColor.ink)
                }
                .background(BGColor.sunken, in: RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous))
        }
        .buttonStyle(BGPressStyle())
    }

    private func deleteDoomed() {
        guard let list = doomed else { return }
        let cover = WishlistCover.photos(of: list, photo: photo).first
        let undo = store.delete(list.id)
        store.show(WishlistNotice(message: "Wishlist deleted", image: cover, action: .init(label: "Undo", run: undo)))
        Transaction.still { doomed = nil }
    }
}
