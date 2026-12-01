import XCTest
@testable import BetterGuests

final class PriceHandleTests: XCTestCase {
    func testDraggingMovesFromTheStartingPriceInSteps() {
        XCTAssertEqual(StayFilters.price(from: 200, dragged: 0), 200)
        XCTAssertEqual(StayFilters.price(from: 200, dragged: 0.02), 200)
        XCTAssertEqual(StayFilters.price(from: 200, dragged: 0.1), 300)
        XCTAssertEqual(StayFilters.price(from: 200, dragged: -0.1), 100)
    }

    func testDraggingPastTheOtherHandleStopsOneStepShort() {
        var filters = StayFilters()
        filters.setMaximumNightly(300)
        filters.setMinimumNightly(StayFilters.price(from: 0, dragged: 1))
        XCTAssertEqual(filters.minimumNightly, 250)
    }
}

@MainActor
final class SearchWhenTests: XCTestCase {
    private func selection(_ start: String, _ end: String) -> DateSelection {
        DateSelection(start: CalendarDay(iso: start), end: CalendarDay(iso: end))
    }

    func testExactAndNearbyDatesReadLikeTheWebsite() {
        var when = SearchWhen(dates: selection("2026-12-04", "2026-12-07"))
        XCTAssertEqual(when.text, "Dec 4 – Dec 7")
        when.flex = .two
        XCTAssertEqual(when.text, "Dec 4 – Dec 7 (± 2)")
    }

    func testFlexibleStaysNameTheLengthAndMonthsInTheOrderPicked() {
        var when = SearchWhen()
        XCTAssertEqual(when.text, "")
        when.mode = .flexible
        XCTAssertEqual(when.text, "A weekend")
        when.length = .month
        when.toggle(month: 3)
        when.toggle(month: 1)
        XCTAssertEqual(when.text, "A month in Mar, Jan")
        when.toggle(month: 3)
        XCTAssertEqual(when.text, "A month in Jan")
    }

    func testAFlexibleSearchDropsTheCalendarDatesWithoutLosingThem() {
        let model = ExploreModel(client: APIClient(source: .unconfigured))
        model.when = SearchWhen(dates: selection("2026-12-04", "2026-12-07"))
        XCTAssertEqual(model.dates.nights, 3)
        model.when.mode = .flexible
        XCTAssertEqual(model.dates, DateSelection())
        XCTAssertTrue(model.isSearching)
        model.when.mode = .dates
        XCTAssertEqual(model.dates.nights, 3)
        model.clearSearch()
        XCTAssertFalse(model.isSearching)
    }

    func testMonthTilesStartThisMonthAndRollIntoNextYear() throws {
        let tiles = MonthTile.upcoming(from: try XCTUnwrap(CalendarDay(iso: "2026-12-01")))
        XCTAssertEqual(tiles.count, 12)
        XCTAssertEqual(tiles.first, MonthTile(month: 12, year: 2026))
        XCTAssertEqual(tiles[1], MonthTile(month: 1, year: 2027))
        XCTAssertEqual(tiles.first?.label, "December")
    }
}

final class DestinationTests: XCTestCase {
    func testEveryCommonWayOfTypingTheSmokyMountainsFindsTheArea() {
        let spellings = [
            "Smoky Mountains", "smokey mountains", "smokey moutnians", "Smoky Mountain", "smoky mtns",
            "the Smokies", "smokeys", "Great Smoky Mountains National Park", "Smoky Mountains, TN",
            "  smoky mountains  ",
        ]
        for spelling in spellings {
            XCTAssertNotNil(Destination.named(spelling), spelling)
        }
    }

    func testStreetsTownsAndOtherMountainsAreNotTheSmokyMountains() {
        for other in ["Smoky Mountains Drive", "Smoky Hill", "Blue Ridge Mountains", "Gatlinburg", ""] {
            XCTAssertNil(Destination.named(other), other)
        }
    }

    @MainActor
    func testSearchingTheSmokiesKeepsTheStaysInsideThem() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let listings = try decoder.decode(ListingList.self, from: Data("""
        {"listings":[
        {"id":"in","title":"Cabin","location":{"city":"Sevierville","region":"TN","latitude":35.868,"longitude":-83.562}},
        {"id":"out","title":"Loft","location":{"city":"Nashville","region":"TN","latitude":36.16,"longitude":-86.78}}
        ]}
        """.utf8)).listings
        let model = ExploreModel(client: APIClient(source: .unconfigured))
        model.query = "smokey moutnians"
        XCTAssertEqual(model.matches(in: listings).map(\.id), ["in"])
    }
}
