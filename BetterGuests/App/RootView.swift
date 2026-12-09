import BetterGuestsUI
import SwiftUI

struct RootView: View {
    @State private var selection = LaunchOptions.string("tab").flatMap(AppTab.init(rawValue:)) ?? .explore
    @State private var paths: [AppTab: [Route]] = [:]
    @State private var openListing: Listing?
    @State private var listingPath: [Route] = []
    @State private var explore = ExploreModel(client: .configured)
    @State private var session = SessionStore(client: .configured)
    @State private var wishlists = WishlistStore()
    @State private var discounts = GuestDiscountStore()
    @State private var stub: String?
    @State private var idClaim: IDClaim?

    @State private var profilePhoto: UIImage?
    @State private var realtime = RealtimeClient()
    @State private var notifications = NotificationsModel()
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("bg.theme") private var theme = AppTheme.system.rawValue
    @State private var needsAge = false
    @Environment(\.scenePhase) private var scenePhase

    private var api: MemberAPI {
        MemberAPI(client: .configured, session: session.provider)
    }

    var body: some View {
        presentations(tabs, inFront: openListing == nil)
            .fullScreenCover(item: $openListing, onDismiss: { listingPath = [] }) { listing in
                presentations(listingStack(for: listing), inFront: true)
            }
            .tint(BGColor.ink)
            .preferredColorScheme(AppTheme(rawValue: theme)?.scheme)
            .task(id: session.user) { await checkAge() }
            .onOpenURL { url in
                if let token = IDHandoff.token(from: url) { idClaim = IDClaim(token: token) }
            }
            .environment(session)
            .environment(wishlists)
            .environment(discounts)
            .environment(realtime)
            .environment(notifications)
            .task(id: session.user) { await watchNotifications() }
            .onChange(of: scenePhase) {
                switch scenePhase {
                case .background: realtime.suspend()
                case .active: realtime.resume()
                default: break
                }
            }
            .errorToast(session.problem)
            .onChange(of: selection) { openListing = nil }
            .onChange(of: session.user, initial: true) { session.rememberSignedInUser() }
            .onChange(of: session.user, initial: true) { wishlists.attach(session.user == nil ? nil : api) }
            .task(id: session.user) { await discounts.load(using: session.user == nil ? nil : api) }
            .task {
                await explore.load()
                await openLaunchRoute()
                if LaunchOptions.string("auth") != nil { session.presentsAuth = true }
            }
            .task(id: session.user?.avatarURL) {
                profilePhoto = nil
                profilePhoto = await ProfileTabIcon.load(session.user?.avatarURL)
            }
            .onChange(of: session.user) {
                if session.user == nil {
                    realtime.reset()
                    notifications.reset()
                    MessageDrafts.clear()
                    paths = [:]
                    openListing = nil
                }
            }
    }

    private var tabs: some View {
        TabView(selection: tabSelection) {
            ForEach(AppTab.bar) { tab in
                stack(for: tab)
                    .tabItem {
                        tabIcon(tab)
                        Text(tab.label)
                    }
                    .badge(badge(for: tab))
                    .tag(tab)
            }
        }
    }

    private func listingStack(for listing: Listing) -> some View {
        NavigationStack(path: $listingPath) {
            destination(.listing(listing))
                .navigationDestination(for: Route.self) { destination($0) }
        }
    }

    private func presentations(_ content: some View, inFront: Bool) -> some View {
        @Bindable var session = session
        @Bindable var wishlists = wishlists
        return content
            .sheet(isPresented: only(when: inFront, $needsAge)) { AgeConfirmSheet(api: api) { needsAge = false } }
            .fullScreenCover(item: only(when: inFront, $idClaim)) { claim in
                IDVerificationView(api: api, claiming: claim.token)
                    .environment(session)
            }
            .sheet(item: only(when: inFront, $wishlists.saving)) { listing in
                SaveToWishlistSheet(listing: listing, photo: cover, viewWishlists: {
                    openListing = nil
                    selection = .wishlists
                })
                    .environment(wishlists)
            }
            .overlay(alignment: .bottom) { wishlistNotice }
            .overlay(alignment: .top) { notificationBanner }
            .animation(BGMotion.hover, value: notifications.banner)
            .stubNotice(only(when: inFront, $stub))
            .sheet(isPresented: only(when: inFront, $session.presentsAuth)) {
                AuthSheet().environment(session)
            }
    }

    private func only<Value>(when inFront: Bool, _ item: Binding<Value?>) -> Binding<Value?> {
        Binding(
            get: { inFront ? item.wrappedValue : nil },
            set: { if inFront { item.wrappedValue = $0 } }
        )
    }

    private func only(when inFront: Bool, _ isPresented: Binding<Bool>) -> Binding<Bool> {
        Binding(
            get: { inFront && isPresented.wrappedValue },
            set: { if inFront { isPresented.wrappedValue = $0 } }
        )
    }

    @ViewBuilder
    private var notificationBanner: some View {
        if let banner = notifications.banner {
            NotificationBanner(
                notification: banner,
                open: { openNotification(banner) },
                dismiss: { notifications.dismissBanner() }
            )
            .padding(.top, 4)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    @ViewBuilder
    private func tabIcon(_ tab: AppTab) -> some View {
        if tab == .profile, let profilePhoto {
            Image(uiImage: ProfileTabIcon.image(photo: profilePhoto, selected: selection == tab, scheme: colorScheme))
        } else {
            Image(systemName: tab.symbol)
                .environment(\.symbolVariants, .none)
        }
    }

    private var tabSelection: Binding<AppTab> {
        Binding(
            get: { selection },
            set: { tab in
                if tab == selection { paths[tab] = [] }
                selection = tab
            }
        )
    }

    private func stack(for tab: AppTab) -> some View {
        NavigationStack(path: Binding(get: { paths[tab] ?? [] }, set: { paths[tab] = $0 })) {
            tabContent(tab)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(BGColor.ground)
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Route.self) { destination($0) }
        }
    }

    private func push(_ route: Route) {
        if openListing != nil {
            listingPath.append(route)
        } else if case .listing(let listing) = route {
            openListing = listing
        } else {
            paths[selection, default: []].append(route)
        }
    }

    @ViewBuilder
    private func tabContent(_ tab: AppTab) -> some View {
        switch tab {
        case .explore:
            ExploreView(model: explore, openMap: { push(.map($0)) }) { push(.listing($0)) }
        case .trips:
            if session.user != nil {
                TripsView(
                    api: api,
                    listing: { explore.listing(id: $0) },
                    open: { push(.trip($0)) },
                    explore: { selection = .explore }
                )
            } else {
                SignInGate(image: "leather-suitcase.png", title: "Sign in to view your trips")
            }
        case .messages:
            if session.user != nil {
                MessagesView(api: api, cover: cover, open: { push(.thread($0)) }, explore: { selection = .explore })
            } else {
                SignInGate(image: "guests.png", title: "Sign in to view your messages")
            }
        case .wishlists:
            if session.user != nil {
                WishlistsView(photo: cover, open: { push(.wishlist($0.id)) }, explore: { selection = .explore }, onBack: nil)
            } else {
                SignInGate(image: "oak-leaf.png", title: "Sign in to view your wishlists")
            }
        case .profile:
            if let user = session.user {
                ProfileView(
                    user: user,
                    api: api,
                    listing: { explore.listing(id: $0) },
                    openListing: { push(.listing($0)) },
                    openNotifications: { push(.notifications) },
                    signOut: { session.signOut() }
                )
            } else {
                ScrollView {
                    VStack(spacing: BGSpace.card) {
                        SignInGate(image: "guests.png", title: "Sign in to view your profile")
                            .containerRelativeFrame(.vertical) { height, _ in height * 0.7 }
                        HelpLinks()
                            .padding(.horizontal, 20)
                            .padding(.bottom, BGSpace.card)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .listing(let listing):
            ListingView(
                listing: listing,
                client: .configured,
                dates: explore.dates,
                guests: explore.party,
                messageHost: { await messageHost(listingID: listing.id) }
            )
            .toolbar(.hidden, for: .tabBar)
        case .trip(let booking):
            if booking.showsStaySheet {
                TripStayView(
                    booking: booking,
                    api: api,
                    listing: explore.listing(id: booking.listingId),
                    actions: tripActions(booking),
                    details: { push(.reservation($0)) }
                )
            } else {
                reservation(booking)
            }
        case .reservation(let booking):
            reservation(booking)
        case .checkout(let booking):
            CheckoutView(bookingID: booking.id, api: api)
                .toolbar(.hidden, for: .tabBar)
        case .review(let bookingID):
            ReviewView(bookingID: bookingID, api: api)
        case .notifications:
            NotificationsView(api: api, open: openNotification)
        case .map(let place):
            MapSearchView(client: .configured, seed: explore, place: place) { push(.listing($0)) }
        case .wishlist(let id):
            SavedListView(
                listID: id,
                listing: { explore.listing(id: $0) },
                openListing: { push(.listing($0)) },
                explore: { selection = .explore }
            )
        case .person(let person):
            OtherProfileView(
                userID: person.id,
                name: person.name,
                avatarURL: person.avatarURL,
                api: api,
                listing: { explore.listing(id: $0) },
                openListing: { push(.listing($0)) },
                reportContext: person.reportConversationID.flatMap { conversation in
                    person.reportTarget.map { .init(conversationID: conversation, target: $0) }
                }
            )
            .toolbar(.hidden, for: .tabBar)
        case .thread(let conversation):
            ThreadView(
                conversation: conversation,
                api: api,
                cover: cover(conversation.listingId),
                openStay: { Task { await openStay(of: conversation) } },
                openPerson: {
                    guard let counterpartyId = conversation.counterpartyId else { return }
                    push(.person(Person(
                        id: counterpartyId,
                        name: conversation.counterpartyName,
                        avatarURL: conversation.avatarURL,
                        reportConversationID: conversation.id,
                        reportTarget: conversation.role == "guest" ? "host" : "guest"
                    )))
                },
                viewStay: { bookingID in
                    guard conversation.role != "host" else { return }
                    Task { await openTrip(id: bookingID) }
                }
            )
            .toolbar(.hidden, for: .tabBar)
        }
    }

    private func reservation(_ booking: Booking) -> some View {
        TripDetailView(
            booking: booking,
            api: api,
            listing: explore.listing(id: booking.listingId),
            actions: tripActions(booking)
        )
        .toolbar(.hidden, for: .tabBar)
    }

    private func tripActions(_ booking: Booking) -> TripActions {
        TripActions(
            showListing: { push(.listing($0)) },
            message: { await messageAbout(booking) },
            checkout: { push(.checkout($0)) },
            review: { push(.review($0)) }
        )
    }

    private func cover(_ listingID: String) -> URL? {
        explore.listing(id: listingID)?.cardPhotoURLs.first
    }

    private var wishlistNotice: some View {
        Group {
            if let notice = wishlists.notice {
                WishlistNoticeView(notice: notice, dismiss: { wishlists.dismissNotice() })
                    .id(notice.id)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(BGMotion.card, value: wishlists.notice?.id)
    }

    private func messageHost(listingID: String) async {
        do {
            push(.thread(try await api.openConversation(listingID: listingID)))
        } catch {
            BGErrorToast.show(APIError.reason(for: error))
        }
    }

    private func messageAbout(_ booking: Booking) async {
        do {
            push(.thread(try await api.openConversation(bookingID: booking.id)))
        } catch {
            BGErrorToast.show(APIError.reason(for: error))
        }
    }

    private func checkAge() async {
        guard session.user != nil, !api.isSample, let status = try? await api.complianceStatus() else { return }
        needsAge = !status.adultConfirmed
    }

    private func badge(for tab: AppTab) -> Int {
        guard session.user != nil else { return 0 }
        switch tab {
        case .trips: return notifications.unread(role: "guest")
        case .messages: return notifications.unreadMessages
        case .profile: return notifications.unread(role: "host")
        case .explore, .wishlists: return 0
        }
    }

    private func watchNotifications() async {
        guard session.user != nil else { return }
        let api = api
        let events = realtime.events(api)
        await notifications.refresh(api: api)
        for await event in events where event.changesInbox || event == .other("notification") {
            await notifications.refresh(api: api)
        }
    }

    private func openNotification(_ item: TripNotification) {
        let api = api
        Task { await notifications.markRead(item, api: api) }
        notifications.dismissBanner()
        guard item.role != "host" else {
            openListing = nil
            selection = .messages
            return
        }
        Task { await openTrip(id: item.bookingId) }
    }

    private func openStay(of conversation: Conversation) async {
        if let match = explore.listing(id: conversation.listingId) {
            push(.listing(match))
        } else {
            BGErrorToast.show("This stay is no longer listed.")
        }
    }

    private func openTrip(id: String) async {
        if let match = try? await api.bookings().first(where: { $0.id == id }) {
            push(.trip(match))
        } else {
            BGErrorToast.show("This trip could not be opened.")
        }
    }

    private func openLaunchRoute() async {
        if let id = LaunchOptions.string("listing"), let match = explore.listing(id: id) {
            push(.listing(match))
        }
        if let id = LaunchOptions.string("trip") { await openTrip(id: id) }
        if let id = LaunchOptions.string("checkout"),
           let match = try? await api.bookings().first(where: { $0.id == id }) {
            paths[selection] = [.checkout(match)]
        }
        if let id = LaunchOptions.string("review") { paths[selection] = [.review(id)] }
        if LaunchOptions.flag("wishlists") { selection = .wishlists }
        if let id = LaunchOptions.string("wishlist") {
            selection = .wishlists
            paths[.wishlists] = [.wishlist(id)]
        }
        if let id = LaunchOptions.string("savetowishlist"), let match = explore.listing(id: id) {
            wishlists.saving = match
        }
        if let place = LaunchOptions.string("map") { paths[selection] = [.map(place == "YES" ? "" : place)] }
        if let id = LaunchOptions.string("thread"),
           let match = try? await api.conversations().first(where: { $0.id == id }) {
            paths[selection] = [.thread(match)]
        }
    }
}
