import BetterGuestsUI
import SwiftUI

struct RootView: View {
    @State private var selection = LaunchOptions.string("tab").flatMap(AppTab.init(rawValue:)) ?? .explore
    @State private var paths: [AppTab: [Route]] = [:]
    @State private var explore = ExploreModel(client: .configured)
    @State private var session = SessionStore(client: .configured)
    @State private var stub: String?
    @State private var reservation: Booking?

    @State private var hosting = HostingModel()
    @State private var profilePhoto: UIImage?
    @State private var realtime = RealtimeClient()
    @State private var notifications = NotificationsModel()
    @State private var cashBackWin: CashBackWin?
    @State private var shownWins: Set<String> = []
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase

    private var isHosting: Bool {
        session.user != nil && (hosting.hasListings || LaunchOptions.flag("hosting"))
    }

    private var api: MemberAPI {
        MemberAPI(client: .configured, session: session.provider)
    }

    var body: some View {
        @Bindable var session = session
        TabView(selection: tabSelection) {
            ForEach(AppTab.visible(hosting: isHosting)) { tab in
                stack(for: tab)
                    .tabItem {
                        tabIcon(tab)
                            .accessibilityLabel(tab.label)
                    }
                    .badge(badge(for: tab))
                    .tag(tab)
            }
        }
        .tint(BGColor.ink)
        .sheet(item: $reservation) { reservationSheet($0) }
        .overlay {
            if let win = cashBackWin {
                CashBackCelebrationView(
                    win: win,
                    close: { closeCashBack(win) },
                    readReview: {
                        closeCashBack(win)
                        push(.review(win.bookingID))
                    }
                )
            }
        }
        .task(id: session.user) { await watchForCashBack() }
        .environment(session)
        .environment(realtime)
        .environment(notifications)
        .overlay(alignment: .top) {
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
        .animation(BGMotion.hover, value: notifications.banner)
        .task(id: session.user) { await watchNotifications() }
        .onChange(of: scenePhase) {
            switch scenePhase {
            case .background: realtime.suspend()
            case .active: realtime.resume()
            default: break
            }
        }
        .stubNotice($stub)
        .sheet(isPresented: $session.presentsAuth) {
            AuthSheet().environment(session)
        }
        .errorToast(session.problem)
        .onChange(of: session.user, initial: true) { session.rememberSignedInUser() }
        .task {
            await explore.load()
            await openLaunchRoute()
            if LaunchOptions.string("auth") != nil { session.presentsAuth = true }
        }
        .task(id: session.user) { await hosting.load(api: api, signedIn: session.user != nil) }
        .task(id: session.user?.avatarURL) {
            profilePhoto = nil
            profilePhoto = await ProfileTabIcon.load(session.user?.avatarURL)
        }
        .onChange(of: session.user) {
            if session.user == nil {
                cashBackWin = nil
                shownWins = []
                realtime.reset()
                notifications.reset()
                MessageDrafts.clear()
                paths = [:]
                reservation = nil
                if selection == .hosting { selection = .profile }
            }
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
        reservation = nil
        paths[selection, default: []].append(route)
    }

    private func reservationSheet(_ booking: Booking) -> some View {
        ReservationView(
            booking: booking,
            api: api,
            message: { await openThread(bookingID: booking.id) },
            onAnswered: answered,
            review: { push(.review($0)) }
        )
        .presentationDragIndicator(.visible)
        .presentationBackground(BGColor.ground)
        .presentationCornerRadius(BGRadius.sheet)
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
                    review: { push(.review($0)) },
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
        case .hosting:
            if session.user != nil {
                HostingView(
                    model: hosting,
                    cover: cover,
                    openReservation: { reservation = $0 },
                    openRequests: { push(.bookingRequests) },
                    openListing: openOwnListing,
                    reload: { Task { await hosting.load(api: api, signedIn: true) } }
                )
            } else {
                SignInGate(image: "guests.png", title: "Sign in to manage your hosting")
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
                messageHost: hosting.owns(listing.id) ? nil : { await messageHost(listingID: listing.id) }
            )
            .toolbar(.hidden, for: .tabBar)
        case .trip(let booking):
            TripDetailView(
                booking: booking,
                api: api,
                listing: explore.listing(id: booking.listingId),
                actions: TripActions(
                    showListing: { push(.listing($0)) },
                    message: { await messageAbout(booking) },
                    checkout: { push(.checkout($0, $1)) },
                    review: { push(.review($0)) }
                )
            )
        case .checkout(let booking, let entry):
            CheckoutView(bookingID: booking.id, api: api, entry: entry)
                .toolbar(.hidden, for: .tabBar)
        case .review(let bookingID):
            ReviewView(bookingID: bookingID, api: api)
        case .bookingRequests:
            BookingRequestsView(
                api: api,
                open: { reservation = $0 },
                message: { await openThread(bookingID: $0.id) },
                onAnswered: answered
            )
            .background(BGColor.ground)
        case .notifications:
            NotificationsView(api: api, open: openNotification)
        case .map(let place):
            MapSearchView(client: .configured, seed: explore, place: place) { push(.listing($0)) }
        case .hostListings:
            HostListingsView(model: hosting, cover: cover, open: openOwnListing)
                .background(BGColor.ground)
        case .thread(let conversation):
            ThreadView(
                conversation: conversation,
                api: api,
                cover: cover(conversation.listingId),
                openStay: { Task { await openStay(of: conversation) } },
                viewStay: { bookingID in
                    Task {
                        if conversation.role == "host" {
                            await openReservation(id: bookingID)
                        } else {
                            await openTrip(id: bookingID)
                        }
                    }
                }
            )
            .toolbar(.hidden, for: .tabBar)
        }
    }

    private func openOwnListing(_ id: String?) {
        guard let id else {
            push(.hostListings)
            return
        }
        if let match = explore.listing(id: id) {
            push(.listing(match))
        } else {
            stub = "Editing a listing is not in the app yet"
        }
    }

    private func cover(_ listingID: String) -> URL? {
        explore.listing(id: listingID)?.cardPhotoURLs.first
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

    private func checkForCashBack() async {
        guard session.user != nil, let items = try? await api.notifications() else { return }
        if cashBackWin == nil {
            cashBackWin = CashBackWin.pick(items, shown: shownWins)
            if let cashBackWin { shownWins.insert(cashBackWin.id) }
        }
    }

    private func watchForCashBack() async {
        guard session.user != nil else { return }
        let api = api
        let events = realtime.events(api)
        await checkForCashBack()
        for await event in events where event == .ready || event == .other("notification") {
            await checkForCashBack()
        }
    }

    private func badge(for tab: AppTab) -> Int {
        guard session.user != nil else { return 0 }
        switch tab {
        case .trips: return notifications.unread(role: "guest")
        case .hosting: return notifications.unread(role: "host")
        case .messages: return notifications.unreadMessages
        case .profile: return isHosting ? 0 : notifications.unread(role: "host")
        case .explore: return 0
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
        Task {
            if item.role == "host" {
                await openReservation(id: item.bookingId)
            } else {
                await openTrip(id: item.bookingId)
            }
        }
    }

    private func closeCashBack(_ win: CashBackWin) {
        cashBackWin = nil
        let api = api
        Task { try? await api.markNotificationRead(id: win.id) }
    }

    private func openReservation(id: String) async {
        if let match = try? await api.hostBookings().first(where: { $0.id == id }) {
            reservation = match
        } else {
            BGErrorToast.show("This reservation could not be opened.")
        }
    }

    private func openThread(bookingID: String) async -> Bool {
        guard let conversation = try? await api.openConversation(bookingID: bookingID) else { return false }
        push(.thread(conversation))
        return true
    }

    private func answered(_ booking: Booking) {
        hosting.apply(booking)
        let api = api
        if !api.isSample { Task { await hosting.refreshQuietly(api: api) } }
    }

    private func openStay(of conversation: Conversation) async {
        if conversation.role == "host", let bookingID = conversation.stay?.bookingId {
            await openReservation(id: bookingID)
        } else if let match = explore.listing(id: conversation.listingId) {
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
            paths[selection] = [.listing(match)]
        }
        if let id = LaunchOptions.string("trip") { await openTrip(id: id) }
        for (key, entry) in [("checkout", CheckoutEntry.checkout), ("photos", .photos)] {
            if let id = LaunchOptions.string(key),
               let match = try? await api.bookings().first(where: { $0.id == id }) {
                paths[selection] = [.checkout(match, entry)]
            }
        }
        if let id = LaunchOptions.string("review") { paths[selection] = [.review(id)] }
        if let id = LaunchOptions.string("reservation"),
           let match = try? await api.hostBookings().first(where: { $0.id == id }) {
            reservation = match
        }
        if LaunchOptions.flag("hostlistings") { paths[selection] = [.hostListings] }
        if LaunchOptions.flag("requests") { paths[selection] = [.bookingRequests] }
        if let place = LaunchOptions.string("map") { paths[selection] = [.map(place == "YES" ? "" : place)] }
        if let id = LaunchOptions.string("thread"),
           let match = try? await api.conversations().first(where: { $0.id == id }) {
            paths[selection] = [.thread(match)]
        }
    }
}
