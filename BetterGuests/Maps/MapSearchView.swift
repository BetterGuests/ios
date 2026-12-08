import BetterGuestsUI
import MapKit
import SwiftUI

private enum TrayStage: Int {
    case closed, half, full
}

struct MapSearchView: View {
    let open: (Listing) -> Void

    @State private var model: ExploreModel
    @State private var camera = MapCameraPosition.camera(MapSearchView.globe)
    @State private var visibleCamera = MapSearchView.globe
    @State private var clusters: [MapCluster] = []
    @State private var areaIDs: Set<String>?
    @State private var foundPlace: String?
    @State private var stage = LaunchOptions.string("tray").flatMap(MapSearchView.stage(named:)) ?? .half
    @State private var dragOffset: CGFloat = 0
    @State private var isTilted = false
    @State private var showsSearch = false
    @State private var showsFilters = LaunchOptions.flag("mapfilters")
    @State private var asksSignIn = false
    @Environment(SessionStore.self) private var session
    @Environment(WishlistStore.self) private var wishlists
    @Environment(GuestDiscountStore.self) private var discounts
    @State private var location = DeviceLocation()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    private static let globe = MapCamera(
        centerCoordinate: CLLocationCoordinate2D(latitude: 30, longitude: -95),
        distance: 24_000_000
    )
    private static let cityDistance: Double = 60_000
    private static let nearbyDistance: Double = 90_000
    private static let tiltDistanceLimit: Double = 200_000
    private static let tiltPitch: Double = 45
    private static let peekHeight: CGFloat = 84
    private static let barHeight: CGFloat = 118
    private static let swipeThreshold: CGFloat = 40
    private static let mapZoom: CGFloat = 0.12
    private static let mapParallax: CGFloat = 0.3
    private static let mapSpace = "mapSearch"

    init(client: APIClient, seed: ExploreModel, place: String, open: @escaping (Listing) -> Void) {
        let model = ExploreModel(client: client)
        model.query = place.isEmpty ? seed.query : place
        model.when = seed.when
        model.party = seed.party
        model.filters = seed.filters
        _model = State(initialValue: model)
        self.open = open
    }

    private static func stage(named name: String) -> TrayStage? {
        ["closed": TrayStage.closed, "half": .half, "full": .full][name]
    }

    private var place: String { model.query.trimmingCharacters(in: .whitespaces) }

    private var regionName: String? {
        ["West Coast", "Midwest", "East Coast", "More places"].first {
            $0.caseInsensitiveCompare(place) == .orderedSame
        }
    }

    private var visible: [Listing] {
        model.listings.filter { listing in
            fitsPlace(listing)
                && (listing.maxGuests ?? 0) >= model.guests
                && model.filters.matches(listing)
        }
    }

    private func fitsPlace(_ listing: Listing) -> Bool {
        if let regionName { return Regions.name(for: listing) == regionName }
        if let destination = Destination.named(place) { return destination.holds(listing) }
        if place.isEmpty || foundPlace == place { return true }
        return listing.place.localizedStandardContains(place) || listing.title.localizedStandardContains(place)
    }

    private var listed: [Listing] {
        guard let areaIDs else { return visible }
        return visible.filter { areaIDs.contains($0.id) }
    }

    private var staysLabel: String {
        let count = listed.count
        let amount = count > 99 ? "99+ stays" : "\(count) \(count == 1 ? "stay" : "stays")"
        return place.isEmpty ? amount : "\(amount) in \(place)"
    }

    private var isReady: Bool {
        if case .ready = model.state { return true }
        return false
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                map(size: proxy.size, topInset: proxy.safeAreaInsets.top, pull: pull(height: proxy.size.height))
                    .ignoresSafeArea()
                if stage != .full { controls }
                tray(height: proxy.size.height, bottomInset: proxy.safeAreaInsets.bottom)
                topBar
                if case .failed(let message) = model.state { failure(message) }
            }
        }
        .background(BGColor.ground)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .sheet(isPresented: $showsSearch) { SearchSheet(model: model) }
        .sheet(isPresented: $showsFilters) { FiltersSheet(model: model) }
        .signInNotice(isPresented: $asksSignIn)
        .task {
            await model.load()
            await flyToPlace()
        }
        .onChange(of: model.query) { Task { await flyToPlace() } }
    }

    private func map(size: CGSize, topInset: CGFloat, pull: CGFloat) -> some View {
        MapReader { reader in
            Map(position: $camera) {
                ForEach(clusters) { cluster in
                    Annotation("\(cluster.ids.count) stays", coordinate: cluster.coordinate) {
                        if cluster.ids.count > 1 {
                            clusterBadge(cluster, size: size)
                        } else if let listing = visible.first(where: { $0.id == cluster.ids.first }) {
                            pricePin(listing)
                        }
                    }
                    .annotationTitles(.hidden)
                }
            }
            .mapStyle(.standard(elevation: .realistic, pointsOfInterest: .excludingAll))
            .mapControlVisibility(.hidden)
            .safeAreaPadding(.top, Self.barHeight + topInset)
            .safeAreaPadding(.bottom, stage == .closed ? Self.peekHeight : size.height * 0.5)
            .coordinateSpace(name: Self.mapSpace)
            .onMapCameraChange(frequency: .onEnd) { context in
                visibleCamera = context.camera
                recluster(reader, size: CGSize(width: size.width, height: size.height + topInset))
            }
            .onChange(of: visible.map(\.id)) {
                recluster(reader, size: CGSize(width: size.width, height: size.height + topInset))
            }
        }
        // Pulling the tray down drifts the map after it at a fraction of the
        // distance and zooms in; pushing it back up reverses both.
        .scaleEffect(1 + Self.mapZoom * pull, anchor: .bottom)
        .offset(y: pull * Self.mapParallax * (trayTop(.closed, height: size.height) - trayTop(.half, height: size.height)))
        .animation(reduceMotion ? nil : BGMotion.card, value: stage)
        .accessibilityLabel(Text("Map of stays"))
    }

    private func recluster(_ reader: MapProxy, size: CGSize) {
        let frame = CGRect(origin: .zero, size: size)
        let points = visible.compactMap { listing -> MapPoint? in
            guard let coordinate = listing.coordinate,
                  let screen = reader.convert(coordinate, to: .named(Self.mapSpace)) else { return nil }
            return MapPoint(id: listing.id, screen: screen, coordinate: coordinate)
        }
        clusters = MapCluster.group(points)
        areaIDs = Set(points.filter { frame.contains($0.screen) }.map(\.id))
    }

    private func pricePin(_ listing: Listing) -> some View {
        Button { open(listing) } label: {
            Text(listing.price.map { Money.wholeDollars(cents: $0.nightlyCents) } ?? listing.title)
                .font(BGFont.sans(14, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(BGColor.onPrimary)
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background(BGColor.primary, in: Capsule())
                .shadow(color: .black.opacity(0.2), radius: 8, y: 6)
                .frame(minHeight: 44)
                .contentShape(Capsule())
        }
        .buttonStyle(BGPressStyle())
        .accessibilityLabel(Text("\(listing.title), \(listing.place)"))
    }

    private func clusterBadge(_ cluster: MapCluster, size: CGSize) -> some View {
        Button { zoom(into: cluster, size: size) } label: {
            Text(cluster.label)
                .font(BGFont.sans(15, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(BGColor.onPrimary)
                .padding(.horizontal, 12)
                .frame(minWidth: 44, minHeight: 44)
                .background(BGColor.primary, in: Capsule())
                .padding(4)
                .background(BGColor.primary.opacity(0.25), in: Capsule())
                .shadow(color: .black.opacity(0.2), radius: 8, y: 6)
        }
        .buttonStyle(BGPressStyle())
        .accessibilityLabel(Text("\(cluster.ids.count) stays, zoom in"))
    }

    /// Flies straight to the deepest level that still shows the cluster's busiest
    /// patch, instead of one level per tap.
    private func zoom(into cluster: MapCluster, size: CGSize) {
        let members = visible.filter { cluster.ids.contains($0.id) }.compactMap(\.coordinate)
        let open = CGSize(width: size.width, height: max(1, size.height * 0.5 - Self.barHeight))
        guard let region = MKCoordinateRegion(zoomingInto: members, viewport: open) else { return }
        fly(to: .region(region))
    }

    private func fly(to target: MapCameraPosition) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 1.2)) { camera = target }
    }

    private func flyToPlace() async {
        guard isReady else { return }
        guard !place.isEmpty else {
            await flyHere()
            return
        }
        let wanted = place
        let matching = visible.compactMap(\.coordinate)
        if regionName != nil {
            if let region = MKCoordinateRegion(framing: matching) { fly(to: .region(region)) }
            return
        }
        if let destination = Destination.named(wanted) {
            fly(to: .region(destination.region))
            return
        }
        let found = try? await CLGeocoder().geocodeAddressString(wanted).first
        guard wanted == place else { return }
        if let center = found?.location?.coordinate {
            foundPlace = wanted
            fly(to: .camera(MapCamera(centerCoordinate: center, distance: Self.cityDistance)))
        } else if let region = MKCoordinateRegion(framing: matching) {
            fly(to: .region(region))
        }
    }

    private func flyHere() async {
        guard let here = await location.current(), place.isEmpty else { return }
        fly(to: .camera(MapCamera(centerCoordinate: here, distance: Self.nearbyDistance)))
    }

    private var summary: String {
        var parts: [String] = []
        if !model.when.text.isEmpty { parts.append(model.when.text) }
        if model.guests > 0 { parts.append("\(model.guests) \(model.guests == 1 ? "guest" : "guests")") }
        return parts.isEmpty ? "Any dates · Add guests" : parts.joined(separator: " · ")
    }

    private var topBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                round("chevron.left", label: "Back") { dismiss() }
                Button { showsSearch = true } label: {
                    VStack(spacing: 1) {
                        Text(place.isEmpty ? "Homes nearby" : place).font(BGFont.sans(14, weight: .semibold))
                        Text(summary).font(BGFont.sans(12)).foregroundStyle(BGColor.ink2)
                    }
                    .lineLimit(1)
                    .foregroundStyle(BGColor.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(BGColor.card, in: Capsule())
                    .shadow(color: .black.opacity(0.14), radius: 12, y: 6)
                    .environment(\.colorScheme, .light)
                }
                .buttonStyle(BGPressStyle())
                round("slider.horizontal.3", label: filtersLabel) { showsFilters = true }
                    .overlay(alignment: .topTrailing) { filterBadge }
            }
            .padding(.horizontal, 12)
            chips
        }
        .padding(.top, 6)
        .padding(.bottom, 8)
        .background {
            if stage == .full { BGColor.ground.ignoresSafeArea(edges: .top) }
        }
    }

    private var filtersLabel: String {
        let count = model.filters.activeCount
        return count > 0 ? "Filters, \(count) active" : "Filters"
    }

    @ViewBuilder
    private var filterBadge: some View {
        if model.filters.activeCount > 0 {
            Text("\(model.filters.activeCount)")
                .font(BGFont.sans(11, weight: .semibold))
                .foregroundStyle(BGColor.bubbleSentInk)
                .frame(width: 18, height: 18)
                .background(BGColor.bubbleSent, in: Circle())
                .allowsHitTesting(false)
        }
    }

    private func round(_ symbol: String, label: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(active ? BGColor.onPrimary : BGColor.ink)
                .frame(width: 44, height: 44)
                .background(active ? BGColor.primary : BGColor.card, in: Circle())
                .shadow(color: .black.opacity(0.14), radius: 12, y: 6)
        }
        .buttonStyle(BGPressStyle())
        .accessibilityLabel(Text(label))
    }

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(FilterAmenity.allCases) { amenity in
                    chip(amenity.label, isOn: model.filters.amenities.contains(amenity)) {
                        model.filters.toggle(amenity)
                    }
                }
                ForEach(StayCategory.allCases.filter { $0 != .any }, id: \.self) { category in
                    chip(category == .unique ? "Unique stay" : category.label, isOn: model.filters.category == category) {
                        model.filters.category = model.filters.category == category ? .any : category
                    }
                }
            }
        }
        .contentMargins(.horizontal, 12, for: .scrollContent)
        .scrollIndicators(.hidden)
    }

    private func chip(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(BGFont.sans(14, weight: .medium))
                .foregroundStyle(BGColor.ink)
                .padding(.horizontal, 16)
                .frame(height: 40)
                .background(isOn ? BGColor.sunken : BGColor.card, in: Capsule())
                .overlay { Capsule().strokeBorder(isOn ? BGColor.ink : BGColor.hairline, lineWidth: isOn ? 2 : 1) }
                .frame(minHeight: 44)
                .contentShape(Capsule())
        }
        .buttonStyle(BGPressStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var controls: some View {
        VStack(spacing: 10) {
            if visibleCamera.distance < Self.tiltDistanceLimit {
                round("cube", label: isTilted ? "Switch to 2D" : "Switch to 3D", active: isTilted, action: toggleTilt)
            }
            round("location", label: "Recenter map") { Task { await recenter() } }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.trailing, 12)
        .padding(.top, Self.barHeight + 12)
    }

    private func toggleTilt() {
        isTilted.toggle()
        fly(to: .camera(MapCamera(
            centerCoordinate: visibleCamera.centerCoordinate,
            distance: visibleCamera.distance,
            heading: visibleCamera.heading,
            pitch: isTilted ? Self.tiltPitch : 0
        )))
    }

    private func recenter() async {
        isTilted = false
        if let here = await location.current() {
            fly(to: .camera(MapCamera(centerCoordinate: here, distance: Self.cityDistance)))
        } else {
            fly(to: .camera(Self.globe))
        }
    }

    private func trayTop(_ stage: TrayStage, height: CGFloat) -> CGFloat {
        switch stage {
        case .full: Self.barHeight
        case .half: height * 0.5
        case .closed: height - Self.peekHeight
        }
    }

    private func liveTrayTop(height: CGFloat) -> CGFloat {
        min(trayTop(.closed, height: height), max(Self.barHeight, trayTop(stage, height: height) + dragOffset))
    }

    /// 0 with the tray at half height or higher, 1 with it fully lowered.
    private func pull(height: CGFloat) -> CGFloat {
        guard !reduceMotion else { return 0 }
        let half = trayTop(.half, height: height)
        let span = trayTop(.closed, height: height) - half
        return min(1, max(0, (liveTrayTop(height: height) - half) / span))
    }

    private func tray(height: CGFloat, bottomInset: CGFloat) -> some View {
        let top = liveTrayTop(height: height)
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: stage == .full ? 0 : BGRadius.sheet,
            topTrailingRadius: stage == .full ? 0 : BGRadius.sheet
        )
        return VStack(spacing: 0) {
            trayHead
            ScrollView {
                results
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    .padding(.bottom, 80 + bottomInset)
            }
            .scrollIndicators(.hidden)
            .accessibilityHidden(stage == .closed)
        }
        .frame(height: max(Self.peekHeight, height - top) + bottomInset, alignment: .top)
        .background(
            BGColor.card
                .clipShape(shape)
                .shadow(color: .black.opacity(0.16), radius: 20, y: -6)
        )
        .clipShape(shape)
        .overlay(alignment: .bottom) {
            if stage == .full { mapPill.padding(.bottom, bottomInset + 16) }
        }
        .offset(y: top)
        .ignoresSafeArea(edges: .bottom)
        .animation(reduceMotion ? nil : BGMotion.card, value: stage)
    }

    private var trayHead: some View {
        Text(isReady ? staysLabel : "Loading stays")
            .font(BGFont.sans(16, weight: .medium))
            .tracking(-0.6)
            .foregroundStyle(BGColor.ink)
            .lineLimit(1)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .padding(.top, 22)
            .padding(.bottom, 12)
            .overlay(alignment: .top) {
                Capsule().fill(BGColor.clear).frame(width: 40, height: 4).padding(.top, 8)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if stage == .closed { stage = .half }
            }
            .gesture(
                DragGesture(coordinateSpace: .global)
                    .onChanged { dragOffset = $0.translation.height }
                    .onEnded { value in
                        let move = value.translation.height
                        withAnimation(reduceMotion ? nil : BGMotion.card) {
                            if move > Self.swipeThreshold {
                                stage = TrayStage(rawValue: stage.rawValue - 1) ?? .closed
                            } else if move < -Self.swipeThreshold {
                                stage = TrayStage(rawValue: stage.rawValue + 1) ?? .full
                            }
                            dragOffset = 0
                        }
                    }
            )
            .accessibilityAddTraits(.isHeader)
            .accessibilityAction(named: Text("Show more of the list")) {
                stage = TrayStage(rawValue: stage.rawValue + 1) ?? .full
            }
            .accessibilityAction(named: Text("Show less of the list")) {
                stage = TrayStage(rawValue: stage.rawValue - 1) ?? .closed
            }
    }

    private var mapPill: some View {
        Button { stage = .half } label: {
            HStack(spacing: 8) {
                Text("Map")
                Image(systemName: "map")
            }
            .font(BGFont.sans(15, weight: .medium))
            .foregroundStyle(BGColor.onPrimary)
            .padding(.horizontal, 20)
            .frame(height: 48)
            .background(BGColor.primary, in: Capsule())
            .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
        }
        .buttonStyle(BGPressStyle())
    }

    private static let columns = [
        GridItem(.flexible(), spacing: 0, alignment: .top),
    ]

    @ViewBuilder
    private var results: some View {
        if case .loading = model.state {
            LazyVGrid(columns: Self.columns, spacing: 20) {
                ForEach(0..<4, id: \.self) { _ in BGListingCardSkeleton() }
            }
        } else if isReady && model.listings.isEmpty {
            EmptyPanel(image: "house.webp", title: "No stays yet", actionLabel: "Check again") {
                Task { await model.load() }
            }
        } else if isReady && listed.isEmpty {
            VStack(spacing: 10) {
                Text("No stays here yet").font(BGFont.sans(19, weight: .medium))
                if model.filters.activeCount > 0 {
                    BGButton("Clear filters", variant: .secondary, size: .md) { model.filters = StayFilters() }
                }
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(BGColor.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, BGSpace.card)
        } else {
            LazyVGrid(columns: Self.columns, spacing: 20) {
                ForEach(listed) { listing in card(listing) }
            }
        }
    }

    private func card(_ listing: Listing) -> some View {
        BGListingCard(
            style: .raised,
            title: listing.title,
            images: listing.cardPhotoURLs,
            meta: "\(listing.location.city) · \(listing.bedsLabel)",
            rating: listing.rating?.average,
            reviewCount: listing.rating?.count ?? 0,
            isNew: listing.isNew,
            price: listing.price.map { Money.wholeDollars(cents: $0.nightlyCents) },
            discount: discounts.label(for: listing.id),
            priceUnit: "night",
            badge: listing.badge,
            isFavorite: wishlists.isSaved(listing.id),
            onFavoriteToggle: {
                wishlists.toggleSave(listing, signedIn: session.user != nil) { asksSignIn = true }
            },
            action: { open(listing) }
        )
    }

    private func failure(_ message: String) -> some View {
        EmptyPanel(image: "camp-lantern.webp", title: "Stays didn’t load", message: message, actionLabel: "Try again") {
            Task {
                await model.load()
                await flyToPlace()
            }
        }
        .background(BGColor.card, in: RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.top, Self.barHeight + 24)
    }
}
