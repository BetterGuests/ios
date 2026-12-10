import BetterGuestsUI
import MapKit
import SwiftUI

struct StayMapView: View {
    let listing: Listing
    let home: CLLocationCoordinate2D
    var closeLabel = "Back to stay"

    @State private var search: NearbySearch
    @State private var camera: MapCameraPosition
    @State private var text = LaunchOptions.string("nearby") ?? ""
    @State private var showsResults = true
    @State private var selected: NearbyPlace?
    @State private var route: [CLLocationCoordinate2D] = []
    @State private var driveSeconds: TimeInterval?
    @State private var isTilted = true
    @State private var visibleCamera: MapCamera?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isSearching: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private static let homeDistance: Double = 2600
    private static let tiltPitch: Double = 45

    init(listing: Listing, home: CLLocationCoordinate2D, client: APIClient, closeLabel: String = "Back to stay") {
        self.listing = listing
        self.home = home
        self.closeLabel = closeLabel
        _search = State(initialValue: NearbySearch(listingID: listing.id, origin: home, client: client))
        _camera = State(initialValue: Self.homeCamera(home, tilted: true))
    }

    private static func homeCamera(_ center: CLLocationCoordinate2D, tilted: Bool) -> MapCameraPosition {
        .camera(MapCamera(centerCoordinate: center, distance: homeDistance, pitch: tilted ? tiltPitch : 0))
    }

    private var isListShown: Bool {
        showsResults && text.trimmingCharacters(in: .whitespaces).count >= NearbySearch.minimumQueryLength
    }

    var body: some View {
        map
            .ignoresSafeArea()
            .overlay(alignment: .top) { topBar }
            .safeAreaInset(edge: .bottom, spacing: 0) { panel }
            .task(id: text) { await search.run(text) }
            .task(id: selected) { await loadRoute() }
            .task { chooseLaunchPlace() }
            .onChange(of: search.results) { chooseLaunchPlace() }
    }

    private func chooseLaunchPlace() {
        guard selected == nil, LaunchOptions.flag("nearbyfirst"), let first = search.results.first else { return }
        choose(first)
    }

    private var map: some View {
        Map(position: $camera) {
            Annotation(listing.title, coordinate: home) { HouseMarker() }
            ForEach(search.results) { place in
                Annotation(place.name, coordinate: place.coordinate, anchor: .bottom) {
                    Button { choose(place) } label: {
                        Image(systemName: "mappin.circle.fill")
                            .font(.system(size: selected == place ? 38 : 30))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, selected == place ? BGColor.accent : BGColor.ink)
                    }
                    .accessibilityLabel(Text(place.name))
                }
                .annotationTitles(.hidden)
            }
            if route.count > 1 {
                MapPolyline(coordinates: route).stroke(MapPalette.route, lineWidth: 5)
                if let driveSeconds {
                    Annotation("Drive time", coordinate: route[route.count / 2], anchor: .bottom) {
                        Text(Self.duration(driveSeconds))
                            .font(BGFont.sans(13, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(MapPalette.route, in: Capsule())
                    }
                    .annotationTitles(.hidden)
                }
            }
        }
        .mapStyle(.standard(elevation: .realistic))
        .mapControlVisibility(.hidden)
        .onMapCameraChange(frequency: .onEnd) { visibleCamera = $0.camera }
        .onTapGesture { isSearching = false }
        .accessibilityLabel(Text("Map around \(listing.title)"))
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button { dismiss() } label: { MapPill(title: closeLabel, systemImage: "arrow.left") }
            Spacer()
            Button(action: toggleTilt) {
                Image(systemName: "cube")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(isTilted ? BGColor.onPrimary : BGColor.ink)
                    .frame(width: 44, height: 44)
                    .background(isTilted ? BGColor.primary : BGColor.card, in: Circle())
                    .shadow(color: .black.opacity(0.14), radius: 12, y: 6)
            }
            .accessibilityLabel(Text(isTilted ? "Switch to 2D" : "Switch to 3D"))
            Button(action: recenter) { MapPill(title: "Recenter") }
        }
        .buttonStyle(BGPressStyle())
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var panel: some View {
        VStack(spacing: 12) {
            Capsule().fill(BGColor.clear).frame(width: 36, height: 4)
            if let selected, !isListShown {
                placeCard(selected)
            } else {
                if isListShown { results }
                searchRow
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .foregroundStyle(BGColor.ink)
        .background(
            BGColor.card
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: BGRadius.sheet, topTrailingRadius: BGRadius.sheet))
                .shadow(color: .black.opacity(0.14), radius: 16, y: -6)
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private var searchRow: some View {
        HStack(spacing: 4) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(BGColor.ink2)
                TextField("Search near \(listing.title)", text: $text)
                    .font(BGFont.sans(16))
                    .focused($isSearching)
                    .submitLabel(.search)
                    .textInputAutocapitalization(.never)
                    .onChange(of: text) {
                        showsResults = true
                        clearRoute()
                    }
                    .onChange(of: isSearching) { if isSearching { showsResults = true } }
                if !text.isEmpty {
                    BGCloseButton("Clear search", tone: .bare, size: .sm) {
                        text = ""
                        clearRoute()
                    }
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 52)
            .background(colorScheme == .dark ? Color.white : BGColor.sunken, in: Capsule())
            .environment(\.colorScheme, .light)
            if isSearching {
                BGButton("Cancel", variant: .ghost, size: .md) {
                    isSearching = false
                    showsResults = false
                }
            }
        }
    }

    @ViewBuilder
    private var results: some View {
        switch search.status {
        case .idle, .loading:
            VStack(alignment: .leading, spacing: 14) {
                ForEach(0..<3, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 8) {
                        BGSkeleton(width: 210, height: 12)
                        BGSkeleton(width: 140, height: 12)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
        case .failed:
            note("Search unavailable. Try again.")
        case .done where search.results.isEmpty:
            note("No results")
        case .done:
            VStack(spacing: 4) {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(search.results) { place in resultRow(place) }
                    }
                }
                .frame(height: min(CGFloat(search.results.count) * 60, isSearching ? 200 : 260))
                if search.usedCategory {
                    Link("Places by Geoapify", destination: URL(string: "https://www.geoapify.com/")!)
                        .font(BGFont.sans(11))
                        .foregroundStyle(BGColor.ink3)
                        .frame(minHeight: 44)
                }
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(BGFont.sans(14))
            .foregroundStyle(BGColor.ink2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
    }

    private func resultRow(_ place: NearbyPlace) -> some View {
        Button { choose(place) } label: {
            HStack(spacing: BGSpace.control) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(place.name).font(BGFont.sans(15, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                    if let detail = place.detail, !detail.isEmpty {
                        Text(detail).font(BGFont.sans(13)).foregroundStyle(BGColor.ink2).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                Text(Miles.format(kilometers: place.distanceKm))
                    .font(BGFont.sans(13))
                    .monospacedDigit()
                    .foregroundStyle(BGColor.ink2)
            }
            .padding(.horizontal, 16)
            .frame(height: 60)
            .background(
                selected == place ? BGColor.sunken : .clear,
                in: RoundedRectangle(cornerRadius: BGRadius.input, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(BGPressStyle())
    }

    private func placeCard(_ place: NearbyPlace) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(place.name).font(BGFont.sans(15, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                    Text("\(Miles.format(kilometers: place.distanceKm)) from \(listing.title)")
                        .font(BGFont.sans(13))
                        .foregroundStyle(BGColor.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                BGCloseButton("Back to search") {
                    clearRoute()
                    showsResults = true
                    isSearching = true
                }
            }
            HStack(spacing: 8) {
                mapsLink("Apple Maps", image: "maps-apple.png", url: appleDirections(to: place))
                mapsLink("Google Maps", image: "maps-google.png", url: googleDirections(to: place))
            }
        }
    }

    private func mapsLink(_ title: String, image: String, url: URL?) -> some View {
        Button {
            if let url { openURL(url) }
        } label: {
            HStack(spacing: 8) {
                Image(uiImage: .bundled(image))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                Text(title).font(BGFont.sans(14, weight: .medium))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(BGColor.sunken, in: Capsule())
        }
        .buttonStyle(BGPressStyle())
    }

    private func choose(_ place: NearbyPlace) {
        isSearching = false
        showsResults = false
        route = [home, place.coordinate]
        driveSeconds = nil
        selected = place
        fit(route)
    }

    private func loadRoute() async {
        guard let selected else { return }
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: home))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: selected.coordinate))
        request.transportType = .automobile
        guard let found = try? await MKDirections(request: request).calculate().routes.first,
              !Task.isCancelled else { return }
        let line = found.polyline
        route = (0..<line.pointCount).map { line.points()[$0].coordinate }
        driveSeconds = found.expectedTravelTime
        fit(route)
    }

    private func fit(_ points: [CLLocationCoordinate2D]) {
        let rects = points.map { MKMapRect(origin: MKMapPoint($0), size: MKMapSize(width: 1, height: 1)) }
        let bounds = rects.reduce(MKMapRect.null) { $0.union($1) }
        let side = max(bounds.width, bounds.height, 3000)
        fly(to: .rect(bounds.insetBy(dx: -side * 0.35, dy: -side * 0.35)))
        isTilted = false
    }

    private func clearRoute() {
        selected = nil
        route = []
        driveSeconds = nil
    }

    private func recenter() {
        clearRoute()
        isTilted = true
        fly(to: Self.homeCamera(home, tilted: true))
    }

    private func toggleTilt() {
        isTilted.toggle()
        let current = visibleCamera ?? MapCamera(centerCoordinate: home, distance: Self.homeDistance)
        let tilted = MapCamera(
            centerCoordinate: current.centerCoordinate,
            distance: current.distance,
            heading: current.heading,
            pitch: isTilted ? Self.tiltPitch : 0
        )
        fly(to: .camera(tilted), seconds: 0.5)
    }

    private func fly(to target: MapCameraPosition, seconds: Double = 1.2) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: seconds)) { camera = target }
    }

    private static func duration(_ seconds: TimeInterval) -> String {
        let total = max(1, Int((seconds / 60).rounded()))
        let hours = total / 60
        let minutes = total % 60
        if hours == 0 { return "\(minutes) min" }
        return minutes == 0 ? "\(hours) hr" : "\(hours) hr \(minutes) min"
    }

    private func appleDirections(to place: NearbyPlace) -> URL? {
        directions("https://maps.apple.com/", [
            "saddr": pair(home), "daddr": pair(place.coordinate), "dirflg": "d",
        ])
    }

    private func googleDirections(to place: NearbyPlace) -> URL? {
        directions("https://www.google.com/maps/dir/", [
            "api": "1", "origin": pair(home), "destination": pair(place.coordinate), "travelmode": "driving",
        ])
    }

    private func directions(_ base: String, _ query: [String: String]) -> URL? {
        var components = URLComponents(string: base)
        components?.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        return components?.url
    }

    private func pair(_ point: CLLocationCoordinate2D) -> String {
        "\(point.latitude),\(point.longitude)"
    }
}

struct NearbyMapCard: View {
    let listing: Listing
    let home: CLLocationCoordinate2D
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            Map(
                initialPosition: .camera(MapCamera(centerCoordinate: home, distance: 2600, pitch: 45)),
                interactionModes: []
            ) {
                Annotation(listing.title, coordinate: home) { HouseMarker() }
                    .annotationTitles(.hidden)
            }
            .allowsHitTesting(false)
            .frame(height: 440)
            .overlay(alignment: .topLeading) {
                MapPill(title: "Expand map", systemImage: "arrow.up.left.and.arrow.down.right").padding(16)
            }
            .overlay(alignment: .bottom) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                    Text("Search near \(listing.title)").font(BGFont.sans(16)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(BGColor.ink2)
                .padding(.horizontal, 16)
                .frame(height: 52)
                .background(BGColor.card, in: Capsule())
                .shadow(color: .black.opacity(0.14), radius: 12, y: 6)
                .environment(\.colorScheme, .light)
                .padding(16)
            }
            .clipShape(RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous))
        }
        .buttonStyle(BGPressStyle())
        .accessibilityLabel(Text("Map around \(listing.title). Expand map and search nearby"))
    }
}
