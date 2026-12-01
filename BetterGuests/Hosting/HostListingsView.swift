import BetterGuestsUI
import SwiftUI

struct HostListingsView: View {
    let model: HostingModel
    let cover: (String) -> URL?
    let open: (String?) -> Void

    @State private var stub: String?
    @Environment(\.dismiss) private var dismiss

    private static let gutter: CGFloat = 16

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BGSpace.card) {
                BGTopBar("Listings", isHeading: true, onBack: { dismiss() })
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 12) {
                        if case .loading = model.state {
                            ForEach(0..<2, id: \.self) { _ in HostListingCardSkeleton() }
                        }
                        ForEach(model.listings) { listing in card(listing) }
                        createCard
                    }
                }
                .contentMargins(.horizontal, Self.gutter, for: .scrollContent)
                .scrollIndicators(.hidden)
                .padding(.horizontal, -Self.gutter)
                Text("Editing, calendars and importing listings are on the website for now.")
                    .font(BGFont.sans(13))
                    .foregroundStyle(BGColor.ink2)
            }
            .padding(.horizontal, Self.gutter)
            .padding(.vertical, 12)
        }
        .background(BGColor.ground)
        .solidStatusBar()
        .toolbar(.hidden, for: .navigationBar)
        .stubNotice($stub)
    }

    private func card(_ listing: HostListing) -> some View {
        Button {
            if listing.isPublished {
                open(listing.id)
            } else {
                stub = "Finishing a draft listing is not in the app yet."
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                photo(listing)
                Text(listing.title).font(BGFont.sans(14, weight: .medium))
                Text([listing.isPublished ? "Published" : "Draft", listing.city ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(BGFont.sans(13))
                    .foregroundStyle(BGColor.ink2)
            }
            .lineLimit(1)
            .foregroundStyle(BGColor.ink)
            .frame(width: 220, alignment: .leading)
        }
        .buttonStyle(BGPressStyle())
    }

    private func photo(_ listing: HostListing) -> some View {
        BGColor.sunken
            .aspectRatio(20 / 19, contentMode: .fit)
            .overlay {
                if let url = cover(listing.id) {
                    BGCardPhotos([url], isPageable: false)
                } else {
                    Image(systemName: "house")
                        .font(.system(size: 34, weight: .light))
                        .foregroundStyle(BGColor.ink3)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: BGRadius.photo, style: .continuous))
            .accessibilityHidden(true)
    }

    private var createCard: some View {
        Button {
            stub = "Creating a listing is not in the app yet."
        } label: {
            VStack(spacing: 10) {
                Image(systemName: "plus").font(.system(size: 28, weight: .light))
                Text("Create listing").font(BGFont.sans(14, weight: .medium))
            }
            .foregroundStyle(BGColor.ink)
            .frame(width: 220, height: 209)
            .background(BGColor.sunken, in: RoundedRectangle(cornerRadius: BGRadius.photo, style: .continuous))
        }
        .buttonStyle(BGPressStyle())
    }
}
