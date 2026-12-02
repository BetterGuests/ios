import BetterGuestsUI
import SwiftUI

struct SaveToWishlistSheet: View {
    let listing: Listing
    let photo: (String) -> URL?
    let viewWishlists: () -> Void

    @Environment(WishlistStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var isCreating = false
    @State private var name = ""

    private static let columns = [GridItem(.flexible(), spacing: 16, alignment: .top), GridItem(.flexible(), spacing: 16, alignment: .top)]

    var body: some View {
        VStack(spacing: 0) {
            WishlistSheetHeader(
                title: isCreating ? "Create wishlist" : "Save to wishlist",
                back: isCreating ? { isCreating = false } : nil,
                close: { dismiss() }
            )
            BGDivider()
            if isCreating { form } else { grid }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { footer }
        .background(BGColor.ground)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(BGRadius.sheet)
        .presentationBackground(BGColor.ground)
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: Self.columns, spacing: 24) {
                if store.lists.isEmpty {
                    firstList
                }
                ForEach(store.lists) { list in tile(list) }
            }
            .padding(24)
        }
    }

    private func tile(_ list: Wishlist) -> some View {
        let included = list.contains(listing.id)
        return Button {
            if store.choose(list, for: listing, viewWishlists: viewWishlists) { dismiss() }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                WishlistCoverView(photos: WishlistCover.photos(of: list, photo: photo))
                    .overlay(alignment: .bottomTrailing) {
                        if included { mark }
                    }
                WishlistCaption(name: list.name, count: list.stays.count)
            }
        }
        .buttonStyle(BGPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(list.name), \(list.stays.count) saved"))
        .accessibilityValue(Text(included ? "Saved here, tap to remove" : "Tap to save here"))
        .accessibilityAddTraits(included ? [.isButton, .isSelected] : .isButton)
    }

    private var firstList: some View {
        Button(action: startCreating) {
            VStack(alignment: .leading, spacing: 8) {
                WishlistCoverView(photos: [])
                WishlistCaption(name: "Your first wishlist", count: 0)
            }
        }
        .buttonStyle(BGPressStyle())
    }

    private var mark: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(BGColor.ink)
            .frame(width: 32, height: 32)
            .background(BGColor.card, in: Circle())
            .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
            .padding(10)
            .accessibilityHidden(true)
    }

    private var form: some View {
        BGTextField("Name", text: $name, helper: "\(name.count)/\(WishlistRules.nameMax) characters")
            .submitLabel(.done)
            .onSubmit(create)
            .onChange(of: name) { _, value in
                if value.count > WishlistRules.nameMax { name = String(value.prefix(WishlistRules.nameMax)) }
            }
            .padding(24)
            .frame(maxHeight: .infinity, alignment: .top)
    }

    private var footer: some View {
        VStack(spacing: 12) {
            BGDivider()
            Group {
                if isCreating {
                    HStack {
                        BGButton("Cancel", variant: .ghost, size: .md) { dismiss() }
                        Spacer()
                        BGButton("Create", variant: .dark, size: .md, action: create)
                    }
                } else {
                    BGButton("Create wishlist", fullWidth: true, action: startCreating)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
        }
        .background(BGColor.ground)
    }

    private func startCreating() {
        name = ""
        isCreating = true
    }

    private func create() {
        if store.createAndSave(named: name, for: listing, viewWishlists: viewWishlists) { dismiss() }
    }
}
