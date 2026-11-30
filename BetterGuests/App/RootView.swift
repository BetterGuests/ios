import BetterGuestsUI
import SwiftUI

struct RootView: View {
    @State private var selection = LaunchOptions.string("tab").flatMap(AppTab.init(rawValue:)) ?? .explore
    @State private var path: [Route] = []
    @State private var explore = ExploreModel(client: .configured)
    @State private var session = SessionStore(client: .configured)
    @State private var stub: String?

    @State private var hosting = HostingModel()

    private var isHosting: Bool {
        session.user != nil && (hosting.hasListings || LaunchOptions.flag("hosting"))
    }

    private var api: MemberAPI {
        MemberAPI(client: .configured, session: session.provider)
    }

    var body: some View {
        @Bindable var session = session
        NavigationStack(path: $path) {
            withBottomBar(
                tabContent.frame(maxWidth: .infinity, maxHeight: .infinity)
            )
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { destination($0) }
        }
        .tint(BGColor.ink)
        .environment(session)
        .stubNotice($stub)
        .sheet(isPresented: $session.presentsAuth) {
            AuthSheet().environment(session)
        }
        .alert(
            "Could not sign out",
            isPresented: Binding(get: { session.problem != nil }, set: { if !$0 { session.problem = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(session.problem ?? "")
        }
        .onChange(of: session.user, initial: true) { session.rememberSignedInUser() }
        .task {
            await explore.load()
            await openLaunchRoute()
            if LaunchOptions.string("auth") != nil { session.presentsAuth = true }
        }
        .task(id: session.user) { await hosting.load(api: api, signedIn: session.user != nil) }
        .onChange(of: session.user) {
            if session.user == nil {
                path = []
                if selection == .hosting { selection = .profile }
            }
        }
    }

    private func withBottomBar<Content: View>(_ content: Content) -> some View {
        content
            .background(BGColor.ground)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                BottomBar(
                    tabs: AppTab.visible(hosting: isHosting),
                    selection: Binding(
                        get: { selection },
                        set: {
                            selection = $0
                            path = []
                        }
                    )
                )
            }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch selection {
        case .explore:
            ExploreView(model: explore) { path.append(.listing($0)) }
        case .trips:
            if session.user != nil {
                TripsView(api: api, cover: cover, open: { path.append(.trip($0)) }, explore: { selection = .explore })
            } else {
                SignInGate(image: "leather-suitcase.png", title: "Sign in to view your trips", message: "Your dates, door codes and hosts live here.")
            }
        case .messages:
            if session.user != nil {
                MessagesView(api: api, cover: cover, open: { path.append(.thread($0)) }, explore: { selection = .explore })
            } else {
                SignInGate(image: "guests.png", title: "Sign in to see your messages", message: "Conversations with your hosts and guests live here.")
            }
        case .hosting:
            if session.user != nil {
                HostingView(
                    model: hosting,
                    cover: cover,
                    openReservation: { path.append(.reservation($0)) },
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
                    openListing: { path.append(.listing($0)) },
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
        case .trip(let booking):
            withBottomBar(
                TripDetailView(
                    booking: booking,
                    api: api,
                    listing: explore.listing(id: booking.listingId),
                    showListing: { path.append(.listing($0)) },
                    message: { Task { await openThread(listingID: booking.listingId) } }
                )
            )
        case .reservation(let booking):
            withBottomBar(
                ReservationView(
                    booking: booking,
                    api: api,
                    message: { Task { await openThread(listingID: booking.listingId) } }
                )
            )
        case .hostListings:
            withBottomBar(
                HostListingsView(model: hosting, cover: cover, open: openOwnListing)
            )
        case .thread(let conversation):
            ThreadView(conversation: conversation, api: api) { bookingID in
                Task { await openTrip(id: bookingID) }
            }
        }
    }

    private func openOwnListing(_ id: String?) {
        guard let id else {
            path.append(.hostListings)
            return
        }
        if let match = explore.listing(id: id) {
            path.append(.listing(match))
        } else {
            stub = "Editing a listing is not in the app yet."
        }
    }

    private func cover(_ listingID: String) -> URL? {
        explore.listing(id: listingID)?.cardPhotoURLs.first
    }

    private func openThread(listingID: String) async {
        if let match = try? await api.conversations().first(where: { $0.listingId == listingID }) {
            path.append(.thread(match))
        } else {
            stub = "Starting a conversation is not connected yet."
        }
    }

    private func openTrip(id: String) async {
        if let match = try? await api.bookings().first(where: { $0.id == id }) {
            path.append(.trip(match))
        }
    }

    private func openLaunchRoute() async {
        if let id = LaunchOptions.string("listing"), let match = explore.listing(id: id) {
            path = [.listing(match)]
        }
        if let id = LaunchOptions.string("trip") { await openTrip(id: id) }
        if let id = LaunchOptions.string("reservation"),
           let match = try? await api.hostBookings().first(where: { $0.id == id }) {
            path = [.reservation(match)]
        }
        if LaunchOptions.flag("hostlistings") { path = [.hostListings] }
        if let id = LaunchOptions.string("thread"),
           let match = try? await api.conversations().first(where: { $0.id == id }) {
            path = [.thread(match)]
        }
    }
}
