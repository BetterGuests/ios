import BetterGuestsUI
import SwiftUI

/// Another member's public profile. Mirrors the web page at /users/[id].
struct OtherProfileView: View {
    let userID: String
    let name: String
    let avatarURL: URL?
    let api: MemberAPI
    let listing: (String) -> Listing?
    let openListing: (Listing) -> Void
    /// Set when we arrived from a conversation; the server needs it to file a report.
    var reportContext: ReportContext?

    struct ReportContext: Equatable {
        let conversationID: String
        let target: String
    }

    @Environment(\.dismiss) private var dismiss
    @State private var profile: PublicProfile?
    @State private var loadFailed = false
    @State private var notFound = false
    @State private var isReporting = false

    private static let gutter: CGFloat = 20

    private var shown: SessionUser {
        let source = profile?.name ?? name
        let parts = source.split(separator: " ", maxSplits: 1).map(String.init)
        return SessionUser(
            firstName: parts.first ?? "",
            lastName: parts.count > 1 ? parts[1] : "",
            avatarURL: profile?.avatarUrl.flatMap { URL(string: $0) } ?? avatarURL,
            bio: "", work: "", lives: ""
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BGSpace.card) {
                bar
                if notFound {
                    EmptyPanel(image: "guests.png", title: "We could not find that profile")
                } else {
                    ProfileCard(
                        user: shown,
                        isVerified: profile?.verified == true,
                        stats: [.reviews(profile?.guestReviews.count), .tenure(since: profile?.memberSince)]
                    )
                    if loadFailed { retry }
                    section("Listings") { listings }
                    section("Reviews") { reviews }
                }
            }
            .padding(.horizontal, Self.gutter)
            .padding(.bottom, BGSpace.card)
        }
        .background(BGColor.ground)
        .solidStatusBar()
        .task { await load() }
        .sheet(isPresented: $isReporting) {
            if let reportContext {
                ReportSheet(
                    name: shown.shortName,
                    target: reportContext.target,
                    conversationID: reportContext.conversationID,
                    api: api
                ) { isReporting = false }
                .presentationDetents([.large])
                .presentationBackground(BGColor.ground)
            }
        }
    }

    private var bar: some View {
        HStack(spacing: 8) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .medium))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(BGPressStyle())
            .accessibilityLabel(Text("Back"))
            Spacer()
            if let id = profile?.id, let url = URL(string: "https://better-guests.com/users/\(id)") {
                ShareLink(item: url) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 17, weight: .medium))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(Text("Share profile"))
            }
            if reportContext != nil {
                Menu {
                    Button("Report \(shown.shortName)", systemImage: "flag") { isReporting = true }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 18, weight: .medium))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text("More"))
            }
        }
        .foregroundStyle(BGColor.ink)
    }

    private var retry: some View {
        VStack(alignment: .leading, spacing: 8) {
            BGBanner(.error, message: "Profile didn’t load.")
            BGButton("Try again", variant: .secondary, size: .md) { Task { await load() } }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            BGDivider().padding(.bottom, 8)
            Text(title)
                .font(BGFont.sans(20, weight: .semibold, relativeTo: .title3))
                .tracking(-0.4)
                .foregroundStyle(BGColor.ink)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var listings: some View {
        let owned = (profile?.listingIds ?? []).compactMap(listing)
        if profile == nil {
            if !loadFailed { ReviewListSkeleton() }
        } else if owned.isEmpty {
            Text("No listings yet").font(BGFont.sans(16)).foregroundStyle(BGColor.ink2)
        } else {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(owned) { place in
                        BGStayTile(title: place.title, images: place.cardPhotoURLs) { openListing(place) }
                    }
                }
            }
            .contentMargins(.horizontal, Self.gutter, for: .scrollContent)
            .scrollIndicators(.hidden)
            .padding(.horizontal, -Self.gutter)
        }
    }

    @ViewBuilder
    private var reviews: some View {
        let all = profile?.guestReviews.reviews ?? []
        if profile == nil {
            if !loadFailed { ReviewListSkeleton() }
        } else if all.isEmpty {
            EmptyPanel(image: "guests.png", title: "No reviews yet")
        } else {
            ProfileReviewList(reviews: all)
        }
    }

    private func load() async {
        loadFailed = false
        notFound = false
        do {
            profile = try await api.publicProfile(id: userID)
        } catch let error as APIError where error == .notFound {
            notFound = true
        } catch {
            loadFailed = true
        }
    }
}
