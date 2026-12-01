import BetterGuestsUI
import SwiftUI

struct RootView: View {
    @State private var selection = LaunchOptions.string("tab").flatMap(AppTab.init(rawValue:)) ?? .explore
    @State private var paths: [AppTab: [Route]] = [:]
    @State private var explore = ExploreModel(client: .configured)
    @State private var session = SessionStore(client: .configured)
    @State private var stub: String?

    @State private var hosting = HostingModel()
    @State private var profilePhoto: UIImage?
    @Environment(\.colorScheme) private var colorScheme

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
                    .tag(tab)
            }
        }
        .tint(BGColor.ink)
        .environment(session)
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
                paths = [:]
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
        paths[selection, default: []].append(route)
    }

    @ViewBuilder
    private func tabContent(_ tab: AppTab) -> some View {
        switch tab {
        case .explore:
            ExploreView(model: explore) { push(.listing($0)) }
        case .trips:
            if session.user != nil {
                TripsView(
                    api: api,
                    listing: { explore.listing(id: $0) },
                    open: { push(.trip($0)) },
                    explore: { selection = .explore }
                )
            } else {
                SignInGate(image: "leather-suitcase.png", title: "Sign in to view your trips", message: "Your dates, door codes and hosts live here.")
            }
        case .messages:
            if session.user != nil {
                MessagesView(api: api, cover: cover, open: { push(.thread($0)) }, explore: { selection = .explore })
            } else {
                SignInGate(image: "guests.png", title: "Sign in to see your messages", message: "Conversations with your hosts and guests live here.")
            }
        case .hosting:
            if session.user != nil {
                HostingView(
                    model: hosting,
                    cover: cover,
                    openReservation: { push(.reservation($0)) },
                    openRequests: { push(.bookingRequests) },
                    openListing: openOwnListing,
                    reload: { Task { await hosting.load(api: api, signedIn: true) } }
                )
            } else {
                SignInGate(image: "guests.png", title: "Sign in to host", message: "Requests, reservations and listings live here.")
            }
        case .profile:
            if let user = session.user {
                ProfileView(
                    user: user,
                    api: api,
                    listing: { explore.listing(id: $0) },
                    openListing: { push(.listing($0)) },
                    signOut: { session.signOut() }
                )
            } else {
                SignInGate(image: "guests.png", title: "Sign in to see your profile", message: "Your account, wishlists and reviews live here.")
            }
        }
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .listing(let listing):
            ListingView(listing: listing, client: .configured, dates: explore.dates, guests: explore.party)
                .toolbar(.hidden, for: .tabBar)
        case .trip(let booking):
            TripDetailView(
                booking: booking,
                api: api,
                listing: explore.listing(id: booking.listingId),
                showListing: { push(.listing($0)) },
                message: { Task { await openThread(listingID: booking.listingId) } }
            )
            .background(BGColor.ground)
        case .reservation(let booking):
            ReservationView(
                booking: booking,
                api: api,
                message: { await openThread(bookingID: booking.id) },
                onAnswered: answered
            )
            .background(BGColor.ground)
        case .bookingRequests:
            BookingRequestsView(
                api: api,
                open: { push(.reservation($0)) },
                message: { await openThread(bookingID: $0.id) },
                onAnswered: answered
            )
            .background(BGColor.ground)
        case .hostListings:
            HostListingsView(model: hosting, cover: cover, open: openOwnListing)
                .background(BGColor.ground)
        case .thread(let conversation):
            ThreadView(
                conversation: conversation,
                api: api,
                cover: cover(conversation.listingId),
                openStay: { Task { await openStay(of: conversation) } },
                viewStay: { bookingID in Task { await openTrip(id: bookingID) } }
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
            stub = "Editing a listing is not in the app yet."
        }
    }

    private func cover(_ listingID: String) -> URL? {
        explore.listing(id: listingID)?.cardPhotoURLs.first
    }

    private func openThread(listingID: String) async {
        if let match = try? await api.conversations().first(where: { $0.listingId == listingID }) {
            push(.thread(match))
        } else {
            stub = "Starting a conversation is not connected yet."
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
            if let match = try? await api.hostBookings().first(where: { $0.id == bookingID }) {
                push(.reservation(match))
            } else {
                BGErrorToast.show("This reservation could not be opened.")
            }
        } else if let match = explore.listing(id: conversation.listingId) {
            push(.listing(match))
        } else {
            BGErrorToast.show("This stay is no longer listed.")
        }
    }

    private func openTrip(id: String) async {
        if let match = try? await api.bookings().first(where: { $0.id == id }) {
            push(.trip(match))
        }
    }

    private func openLaunchRoute() async {
        if let id = LaunchOptions.string("listing"), let match = explore.listing(id: id) {
            paths[selection] = [.listing(match)]
        }
        if let id = LaunchOptions.string("trip") { await openTrip(id: id) }
        if let id = LaunchOptions.string("reservation"),
           let match = try? await api.hostBookings().first(where: { $0.id == id }) {
            paths[selection] = [.reservation(match)]
        }
        if LaunchOptions.flag("hostlistings") { paths[selection] = [.hostListings] }
        if LaunchOptions.flag("requests") { paths[selection] = [.bookingRequests] }
        if let id = LaunchOptions.string("thread"),
           let match = try? await api.conversations().first(where: { $0.id == id }) {
            paths[selection] = [.thread(match)]
        }
    }
}
