import XCTest
@testable import BetterGuests

final class DestinationSearchTests: XCTestCase {
    private let listingJSON = #"{"id":"l1","title":"Quiet Loft","location":{"city":"Gatlinburg","region":"TN","latitude":35.7,"longitude":-83.5}}"#

    func testSuggestAsksTheServerAndReadsListingCounts() async throws {
        let client = StubServer.client(.init(body: #"{"suggestions":[{"id":"smokies","name":"Great Smoky Mountains","label":"Great Smoky Mountains, TN","kind":"national_park","source":"catalog","center":{"lat":35.6,"lon":-83.5},"listing_count":1}]}"#))
        let found = try await client.suggestDestinations("  smok ")
        XCTAssertEqual(found.first?.name, "Great Smoky Mountains")
        XCTAssertEqual(found.first?.title, "Great Smoky Mountains, TN")
        XCTAssertEqual(found.first?.staysLabel, "1 stay")
        let seen = try XCTUnwrap(StubServer.seen.first)
        XCTAssertEqual(seen.method, "GET")
        XCTAssertEqual(seen.url.path, "/api/v1/destinations/suggest")
        XCTAssertEqual(URLComponents(url: seen.url, resolvingAgainstBaseURL: false)?.queryItems, [URLQueryItem(name: "q", value: "smok")])
    }

    func testBlankOrTooLongTextSkipsTheServer() async throws {
        let client = StubServer.client(.init(body: #"{"suggestions":[]}"#))
        let blank = try await client.suggestDestinations("   ")
        let long = try await client.suggestDestinations(String(repeating: "a", count: 121))
        XCTAssertEqual(blank, [])
        XCTAssertEqual(long, [])
        XCTAssertTrue(StubServer.seen.isEmpty)
    }

    func testServerWithoutPlaceSearchGivesNoSuggestions() async throws {
        let client = StubServer.client(.init(status: 404, body: #"{"error":"not found"}"#))
        let found = try await client.suggestDestinations("austin")
        XCTAssertEqual(found, [])
    }

    func testSearchSendsPlaceGuestsAndBothDates() async throws {
        let client = StubServer.client(.init(body: #"{"status":"ok","destination":{"id":"gat","name":"Gatlinburg","label":"Gatlinburg, TN","kind":"city","source":"listings","center":{"lat":35.7,"lon":-83.5}},"listings":[\#(listingJSON)],"counts":{"in_area":1,"fit_guests":1,"matching":1}}"#))
        let request = SearchRequest(
            place: " Gatlinburg ",
            guests: 3,
            dates: DateSelection(start: CalendarDay(iso: "2027-01-02"), end: CalendarDay(iso: "2027-01-05"))
        )
        let result = try await client.searchListings(request)
        XCTAssertEqual(result?.status, .ok)
        XCTAssertEqual(result?.destination?.name, "Gatlinburg")
        XCTAssertEqual(result?.listings.map(\.id), ["l1"])
        XCTAssertEqual(result?.counts.matching, 1)
        let seen = try XCTUnwrap(StubServer.seen.first)
        XCTAssertEqual(seen.url.path, "/api/v1/listings/search")
        XCTAssertEqual(URLComponents(url: seen.url, resolvingAgainstBaseURL: false)?.queryItems, [
            URLQueryItem(name: "q", value: "Gatlinburg"),
            URLQueryItem(name: "guests", value: "3"),
            URLQueryItem(name: "check_in", value: "2027-01-02"),
            URLQueryItem(name: "check_out", value: "2027-01-05"),
        ])
    }

    func testHalfChosenDatesAreLeftOut() {
        let request = SearchRequest(place: "Austin", guests: 0, dates: DateSelection(start: CalendarDay(iso: "2027-01-02"), end: nil))
        XCTAssertEqual(request.queryItems, [URLQueryItem(name: "q", value: "Austin")])
    }

    func testUnknownPlaceCarriesSuggestions() async throws {
        let client = StubServer.client(.init(body: #"{"status":"unknown_destination","destination":null,"suggestions":[{"id":"a","name":"Austin","label":"Austin, TX","listing_count":2}],"listings":[],"counts":{"in_area":0,"fit_guests":0,"matching":0}}"#))
        let result = try await client.searchListings(SearchRequest(place: "Austn"))
        XCTAssertEqual(result?.status, .unknownDestination)
        XCTAssertEqual(result?.suggestions.map(\.name), ["Austin"])
        let empty = SearchEmptyState(result, place: "Austn", filteredOut: false)
        XCTAssertEqual(empty.title, "We could not find “Austn”")
        XCTAssertEqual(empty.message, "Check the spelling, or pick one of the places below.")
    }

    func testNewStatusesReadAsOk() async throws {
        let client = StubServer.client(.init(body: #"{"status":"something_new","listings":[],"counts":{"in_area":0,"fit_guests":0,"matching":0}}"#))
        let result = try await client.searchListings(SearchRequest(place: "Austin"))
        XCTAssertEqual(result?.status, .ok)
    }

    func testServerWithoutSearchFallsBackToLocalMatching() async throws {
        let client = StubServer.client(.init(status: 404, body: #"{"error":"not found"}"#))
        let result = try await client.searchListings(SearchRequest(place: "Austin"))
        XCTAssertNil(result)
    }

    func testEmptyStatesMatchTheWebsite() throws {
        let body = #"{"status":"too_many_guests","destination":{"id":"gat","name":"Gatlinburg","label":"Gatlinburg, TN"},"listings":[],"counts":{"in_area":2,"fit_guests":0,"matching":0}}"#
        let result = try JSONDecoder.betterGuests.decode(ListingSearch.self, from: Data(body.utf8))
        let crowded = SearchEmptyState(result, place: "gatlinburg", filteredOut: false)
        XCTAssertEqual(crowded.message, "2 stays are in Gatlinburg, but none sleeps your group.")
        let filtered = SearchEmptyState(result, place: "gatlinburg", filteredOut: true)
        XCTAssertEqual(filtered.title, "Your filters hide every stay here")
    }
}
