import XCTest
@testable import A31Core

final class DaylightTests: XCTestCase {
    private func night(_ day: DayKey, _ time: String) -> Bool { Daylight.isNight(Dates.date(day, time)) }

    func testWinter() { // Aufgang gegen 8:25, Untergang gegen 16:20
        XCTAssertTrue(night("2026-12-30", "08:05"))
        XCTAssertFalse(night("2026-12-30", "08:45"))
        XCTAssertFalse(night("2026-12-30", "16:00"))
        XCTAssertTrue(night("2026-12-30", "16:40"))
        XCTAssertTrue(night("2026-12-30", "00:00"))
    }

    func testSummer() { // Aufgang gegen 5:05, Untergang gegen 21:35, Sommerzeit
        XCTAssertTrue(night("2026-06-21", "04:45"))
        XCTAssertFalse(night("2026-06-21", "05:25"))
        XCTAssertFalse(night("2026-06-21", "21:15"))
        XCTAssertTrue(night("2026-06-21", "21:55"))
    }
}
