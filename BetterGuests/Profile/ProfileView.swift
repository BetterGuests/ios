import BetterGuestsUI
import PhotosUI
import SwiftUI

struct ProfileView: View {
    let user: SessionUser
    let api: MemberAPI
    let listing: (String) -> Listing?
    let openListing: (Listing) -> Void
    let openHosting: (() -> Void)?
    let openNotifications: () -> Void
    let signOut: () -> Void

    @Environment(SessionStore.self) private var session
    @Environment(NotificationsModel.self) private var notifications
    @State private var profile: PublicProfile?
    @State private var stamps: [TravelStamp]?
    @State private var loadFailed = false
    @State private var isEditing = false
    @State private var stub: String?
    @State private var showsGallery = false
    @State private var showsSettings = false
    @State private var banner: URL?
    @State private var cropShape = CropShape.avatar
    @State private var showsPicker = false
    @State private var picked: PhotosPickerItem?
    @State private var crop: PendingCrop?
    @State private var showsPreview = false
    @State private var confirmsBannerRemoval = false

    struct PendingCrop: Identifiable {
        let id = UUID()
        let image: UIImage
        let shape: CropShape
    }
    @State private var checksID = false
    @State private var confirmsIDErase = false

    private static let gutter: CGFloat = 20

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: BGSpace.card) {
                    actions
                    bannerHeader
                    ProfileCard(
                        user: user,
                        isVerified: profile?.verified == true,
                        stats: stats,
                        changePhoto: { choose(.avatar) }
                    )
                    if loadFailed { retry }
                    about
                    if let stamps, !stamps.isEmpty {
                        section("My travel stamps") {
                            TravelStampsRow(stamps: stamps, gutter: Self.gutter)
                        }
                    }
                    section("Reviews") { reviews }
                        .id("reviews")
                    section("Listings") { listings }
                    account.id("account")
                }
                .padding(.horizontal, Self.gutter)
                .padding(.bottom, BGSpace.card)
            }
            .task {
                await load()
                if let anchor = LaunchOptions.string("profileanchor") {
                    try? await Task.sleep(for: .milliseconds(400))
                    proxy.scrollTo(anchor, anchor: .top)
                }
            }
        }
        .solidStatusBar()
        .stubNotice($stub)
        .sheet(isPresented: $showsSettings) {
            SettingsView(user: user, api: api, signOut: signOut)
        }
        .photosPicker(isPresented: $showsPicker, selection: $picked, matching: .images)
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task { await open(item) }
        }
        .sheet(item: $crop) { pending in
            ImageCropper(image: pending.image, shape: pending.shape, save: { try await store($0, shape: pending.shape) }) {
                crop = nil
            }
            .presentationDetents([.large])
            .presentationBackground(BGColor.ground)
        }
        .sheet(isPresented: $showsPreview) {
            if let id = profile?.id {
                OtherProfileView(
                    userID: id, name: user.name, avatarURL: user.avatarURL,
                    api: api, listing: listing,
                    openListing: { showsPreview = false; openListing($0) }
                )
                .presentationBackground(BGColor.ground)
            }
        }
        .confirmationDialog("Remove banner?", isPresented: $confirmsBannerRemoval, titleVisibility: .visible) {
            Button("Remove banner", role: .destructive) { Task { await removeBanner() } }
        } message: {
            Text("Your profile will have no banner.")
        }
        .fullScreenCover(isPresented: $checksID) {
            IDVerificationView(api: api, updating: profile?.verified == true) { _ in
                Task { await load() }
            }
        }
        .confirmationDialog("Delete your ID data?", isPresented: $confirmsIDErase, titleVisibility: .visible) {
            Button("Delete ID data", role: .destructive) { Task { await eraseIDData() } }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("This erases the record of your ID check. You may need to verify again to book or host.")
        }
        .sheet(isPresented: $isEditing) {
            EditProfileSheet(user: user, changePhoto: { isEditing = false; choose(.avatar) }) {
                try await session.saveProfile($0)
            }
        }
        .onAppear {
            if LaunchOptions.flag("editprofile") { isEditing = true }
        }
        #if DEBUG
        .fullScreenCover(isPresented: $showsGallery) {
            GalleryView { showsGallery = false }
        }
        #endif
    }

    private var stats: [ProfileStat] {
        [
            .trips(stamps),
            .reviews(profile?.guestReviews.count),
            .tenure(since: profile?.memberSince),
        ]
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Spacer()
            if let id = profile?.id, let url = URL(string: "https://better-guests.com/users/\(id)") {
                ShareLink(item: url) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(BGColor.ink)
                        .frame(width: 48, height: 48)
                        .background(BGColor.sunken, in: Circle())
                }
                .buttonStyle(BGPressStyle())
                .accessibilityLabel(Text("Share profile"))
            }
            if profile?.id != nil {
                BGButton("Preview", variant: .secondary, size: .md) { showsPreview = true }
            }
            BGButton("Edit", variant: .deny, size: .md) { isEditing = true }
        }
        .padding(.top, 8)
    }

    private var bannerHeader: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if let banner {
                    AsyncImage(url: banner) { phase in
                        if let image = phase.image { image.resizable().scaledToFill() } else { BGColor.sunken }
                    }
                } else {
                    BGColor.sunken
                }
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(3, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous))
            .accessibilityHidden(true)
            Menu {
                Button(banner == nil ? "Add banner" : "Change banner", systemImage: "photo") { choose(.banner) }
                if banner != nil {
                    Button("Remove banner", systemImage: "trash", role: .destructive) { confirmsBannerRemoval = true }
                }
            } label: {
                Label(banner == nil ? "Add banner" : "Change banner", systemImage: "camera.fill")
                    .font(BGFont.sans(14, weight: .medium))
                    .foregroundStyle(BGColor.ink)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .background(BGColor.card, in: Capsule())
            }
            .padding(10)
        }
    }

    private func choose(_ shape: CropShape) {
        cropShape = shape
        picked = nil
        showsPicker = true
    }

    private func open(_ item: PhotosPickerItem) async {
        defer { picked = nil }
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
            stub = "We could not open that picture. Try another."
            return
        }
        crop = PendingCrop(image: image, shape: cropShape)
    }

    private func store(_ jpeg: Data, shape: CropShape) async throws {
        switch shape {
        case .avatar: try await session.savePhoto(jpeg)
        case .banner: banner = try await api.saveBanner(jpeg) ?? banner
        }
        crop = nil
    }

    private func removeBanner() async {
        do {
            try await api.removeBanner()
            banner = nil
        } catch {
            stub = ProfileImage.describe(error)
        }
    }

    private var retry: some View {
        VStack(alignment: .leading, spacing: 8) {
            BGBanner(.error, message: "Profile didn’t load.")
            BGButton("Try again", variant: .secondary, size: .md) {
                Task { await load() }
            }
        }
    }

    @ViewBuilder
    private var about: some View {
        let isVerified = profile?.verified == true
        if !user.work.isEmpty || isVerified || !user.bio.isEmpty {
            VStack(alignment: .leading, spacing: BGSpace.control) {
                if !user.work.isEmpty { fact("briefcase", "My work: \(user.work)") }
                if isVerified { fact("Identity verified") { BGVerifiedStamp(size: 24) } }
                if !user.bio.isEmpty {
                    Text(user.bio)
                        .font(BGFont.sans(16))
                        .lineSpacing(4)
                        .padding(.top, 4)
                }
            }
            .foregroundStyle(BGColor.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func fact(_ symbol: String, _ text: String) -> some View {
        fact(text) {
            Image(systemName: symbol)
                .font(.system(size: 21, weight: .light))
        }
    }

    private func fact<Mark: View>(_ text: String, @ViewBuilder mark: () -> Mark) -> some View {
        HStack(spacing: BGSpace.control) {
            mark()
                .frame(width: 28)
                .accessibilityHidden(true)
            Text(text).font(BGFont.sans(16))
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            BGDivider()
                .padding(.bottom, 8)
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

    @ViewBuilder
    private var listings: some View {
        let owned = (profile?.listingIds ?? []).compactMap(listing)
        if owned.isEmpty {
            EmptyPanel(image: "house.webp", title: "No listings yet", actionLabel: "List your place") {
                stub = "Listing a place is not in the app yet"
            }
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

    private var account: some View {
        VStack(spacing: 0) {
            if notifications.unreadCount > 0 {
                BGRow("Notifications", value: "\(notifications.unreadCount) new", action: openNotifications) {
                    Image(systemName: "bell")
                }
            } else {
                BGRow("Notifications", action: openNotifications) { Image(systemName: "bell") }
            }
            if let openHosting {
                BGRow("Hosting", action: openHosting) {
                    Image(systemName: "key")
                }
            }
            BGRow(
                profile?.verified == true ? "Update your ID" : "Verify your ID",
                sub: profile?.verified == true ? "Identity verified" : "Needed to book or host",
                action: { checksID = true }
            ) {
                Image(systemName: "person.text.rectangle")
            }
            BGRow("Delete my ID data", action: { confirmsIDErase = true }) {
                Image(systemName: "trash")
            }
            #if DEBUG
            BGRow("Component gallery", sub: "Debug builds only", action: { showsGallery = true }) {
                Image(systemName: "square.grid.2x2")
            }
            #endif
            BGRow("Settings", action: { showsSettings = true }) {
                Image(systemName: "gearshape")
            }
            HelpLinks()
            BGRow("Sign out", action: signOut) {
                Image(systemName: "rectangle.portrait.and.arrow.right")
            }
        }
        .padding(.top, 8)
    }

    private func eraseIDData() async {
        do {
            try await api.deleteIDData()
            BGErrorToast.show("Your ID data was deleted.")
            await load()
        } catch {
            BGErrorToast.show(APIError.reason(for: error))
        }
    }

    private func load() async {
        loadFailed = false
        async let loadedProfile = api.profile()
        async let loadedBookings = api.bookings()
        async let loadedBanner = api.bannerURL()
        do {
            profile = try await loadedProfile
        } catch {
            loadFailed = true
        }
        banner = try? await loadedBanner
        do {
            stamps = TravelStamp.earned(from: try await loadedBookings)
        } catch {
            loadFailed = true
        }
    }
}
