import BetterGuestsUI
import SwiftUI

struct ProfileView: View {
    let user: SessionUser
    let api: MemberAPI
    let listing: (String) -> Listing?
    let openListing: (Listing) -> Void
    let signOut: () -> Void

    @State private var profile: PublicProfile?
    @State private var tab = LaunchOptions.string("profiletab") ?? "wishlists"
    @State private var stub: String?
    @State private var showsGallery = false

    var body: some View {
        ScrollView {
            VStack(spacing: BGSpace.control) {
                hero
                about
                actions
                BGSegmented(
                    "Profile sections",
                    options: [
                        BGSegmentOption("wishlists", label: "Wishlists"),
                        BGSegmentOption("listings", label: "Listings"),
                        BGSegmentOption("reviews", label: "Reviews"),
                    ],
                    selection: $tab
                )
                panel
                account
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .solidStatusBar()
        .stubNotice($stub)
        .task { profile = try? await api.profile() }
        #if DEBUG
        .fullScreenCover(isPresented: $showsGallery) {
            GalleryView { showsGallery = false }
        }
        #endif
    }

    private var hero: some View {
        VStack(spacing: 8) {
            Button {
                stub = "Changing your banner is not in the app yet."
            } label: {
                RoundedRectangle(cornerRadius: BGRadius.photo, style: .continuous)
                    .fill(BGColor.sunken)
                    .frame(height: 132)
            }
            .buttonStyle(BGPressStyle())
            .accessibilityLabel(Text("Change your banner"))
            .padding(.top, 8)
            Button {
                stub = "Changing your photo is not in the app yet."
            } label: {
                BGAvatar(name: user.name, url: user.avatarURL, size: .lg)
                    .overlay { Circle().strokeBorder(BGColor.ground, lineWidth: 4).padding(-4) }
            }
            .buttonStyle(BGPressStyle())
            .accessibilityLabel(Text("Change your photo"))
            .padding(.top, -60)
            HStack(spacing: 8) {
                Text(user.name)
                    .font(BGFont.serif(32))
                    .foregroundStyle(BGColor.ink)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                if profile?.verified == true {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(BGColor.verifiedInk)
                        .accessibilityLabel(Text("ID verified"))
                }
            }
            if let since = profile.map({ Dates.monthYear($0.memberSince) }), !since.isEmpty {
                Text("Member since \(since)").font(BGFont.sans(14)).foregroundStyle(BGColor.ink2)
            }
        }
    }

    private var about: some View {
        VStack(spacing: 8) {
            if !user.bio.isEmpty {
                Text(user.bio).font(BGFont.sans(15)).multilineTextAlignment(.center)
            }
            if !user.work.isEmpty { fact("briefcase", user.work) }
            if !user.lives.isEmpty { fact("mappin.and.ellipse", "Lives in \(user.lives)") }
        }
        .foregroundStyle(BGColor.ink)
    }

    private func fact(_ symbol: String, _ text: String) -> some View {
        Label(text, systemImage: symbol)
            .font(BGFont.sans(14))
            .foregroundStyle(BGColor.ink2)
    }

    private var actions: some View {
        HStack(spacing: 8) {
            BGButton("Edit profile", variant: .secondary, size: .md) {
                stub = "Editing your profile is not in the app yet."
            }
            if let id = profile?.id, let url = URL(string: "https://better-guests.com/users/\(id)") {
                ShareLink(item: url) {
                    Label("Share", systemImage: "square.and.arrow.up")
                        .font(BGFont.sans(15, weight: .medium))
                        .foregroundStyle(BGColor.ink)
                        .padding(.horizontal, 20)
                        .frame(height: 48)
                        .background(BGColor.card, in: Capsule())
                        .overlay { Capsule().strokeBorder(BGColor.secondaryBorder, lineWidth: 1) }
                }
            }
        }
    }

    @ViewBuilder
    private var panel: some View {
        switch tab {
        case "listings":
            let owned = (profile?.listingIds ?? []).compactMap(listing)
            if owned.isEmpty {
                EmptyPanel(
                    image: "house.webp",
                    title: "No listings yet",
                    message: "Places you list will show up here.",
                    actionLabel: "List your place"
                ) { stub = "Listing a place is not in the app yet." }
            } else {
                ForEach(owned) { place in
                    BGListingCard(title: place.title, images: place.cardPhotoURLs) { openListing(place) }
                }
            }
        case "reviews":
            reviews
        default:
            EmptyPanel(
                image: "guests.png",
                title: "No saved stays in the app yet",
                message: "Saving is not connected. Your wishlists are on the website."
            )
        }
    }

    @ViewBuilder
    private var reviews: some View {
        let all = profile?.guestReviews.reviews ?? []
        if all.isEmpty {
            EmptyPanel(image: "guests.png", title: "No reviews yet", message: "Reviews from your hosts will show up here.")
        } else {
            VStack(alignment: .leading, spacing: BGSpace.control) {
                ForEach(all) { review in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 12) {
                            BGAvatar(name: review.authorName, size: .sm)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(review.authorName).font(BGFont.sans(15, weight: .semibold))
                                Text("\(String(repeating: "★", count: review.rating)) · \(Dates.monthYear(review.createdAt))")
                                    .font(BGFont.sans(13))
                                    .foregroundStyle(BGColor.ink2)
                                    .accessibilityLabel(Text("Rated \(review.rating) out of 5, \(Dates.monthYear(review.createdAt))"))
                            }
                        }
                        Text(review.comment).font(BGFont.sans(15))
                    }
                    .foregroundStyle(BGColor.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var account: some View {
        VStack(spacing: 0) {
            #if DEBUG
            BGRow("Component gallery", sub: "Debug builds only", action: { showsGallery = true }) {
                Image(systemName: "square.grid.2x2")
            }
            #endif
            BGRow("Sign out", action: signOut) {
                Image(systemName: "rectangle.portrait.and.arrow.right")
            }
        }
        .padding(.top, BGSpace.control)
    }
}
