@testable import A31Core
import XCTest

final class BearTests: XCTestCase {
    func testSeasonsAndChristmas() {
        XCTAssertEqual(BearSeason.on("2026-12-28"), .christmas)
        XCTAssertEqual(BearSeason.on("2027-01-02"), .winter)
        XCTAssertEqual(BearSeason.on("2027-03-01"), .spring)
        XCTAssertEqual(BearSeason.on("2027-06-01"), .summer)
        XCTAssertEqual(BearSeason.on("2027-09-01"), .autumn)
    }

    func testTurnOfYear() {
        XCTAssertEqual(BearSeason.on("2026-12-30"), .christmas)
        XCTAssertEqual(BearSeason.on("2026-12-31"), .newYearsEve)
        XCTAssertEqual(BearSeason.on("2027-01-01"), .newYear)
        XCTAssertEqual(BearSeason.on("2027-01-31"), .winter)
        XCTAssertTrue(BearSeason.on("2026-12-31").isWinter)
        XCTAssertTrue(BearSeason.on("2026-12-31").isFestive)
        XCTAssertFalse(BearSeason.on("2027-01-02").isFestive)
    }

    func testWinterIncludesChristmasAndLeapDay() {
        XCTAssertFalse(BearSeason.on("2027-11-30").isWinter)
        XCTAssertTrue(BearSeason.on("2027-12-01").isWinter)
        XCTAssertTrue(BearSeason.on("2028-01-01").isWinter)
        XCTAssertTrue(BearSeason.on("2028-02-29").isWinter)
        XCTAssertFalse(BearSeason.on("2028-03-01").isWinter)
    }

    func testPalmSundayThroughEasterMonday() {
        XCTAssertEqual(BearSeason.on("2026-03-28"), .spring)
        XCTAssertEqual(BearSeason.on("2026-03-29"), .easter)
        XCTAssertEqual(BearSeason.on("2026-04-06"), .easter)
        XCTAssertEqual(BearSeason.on("2026-04-07"), .spring)
        XCTAssertEqual(BearSeason.on("2027-03-28"), .easter)
        XCTAssertEqual(BearSeason.on("2038-04-26"), .easter)
    }
}
