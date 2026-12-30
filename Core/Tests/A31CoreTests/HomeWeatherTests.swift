import XCTest
@testable import A31Core

final class HomeWeatherTests: XCTestCase {
    func testLookFromCondition() {
        func look(_ c: String, _ cover: Double = 0.5) -> WeatherLook { WeatherLook(condition: c, cover: cover) }
        XCTAssertEqual(look("mostlyClear"), .clear)
        XCTAssertEqual(look("partlyCloudy"), .partly)
        XCTAssertEqual(look("mostlyCloudy"), .cloudy)
        XCTAssertEqual(look("foggy"), .fog)
        XCTAssertEqual(look("drizzle"), .rain)
        XCTAssertEqual(look("strongStorms"), .storm)
        XCTAssertEqual(look("flurries"), .snow)
        // Sagt nichts über den Himmel: Bewölkung entscheidet
        XCTAssertEqual([look("windy", 0.1), look("windy", 0.5), look("neu", 0.9)], [.clear, .partly, .cloudy])
    }

    func testAge() {
        let now = Date(), w = HomeWeather(look: .rain, night: false, at: now)
        XCTAssertTrue(w.isFresh(now.addingTimeInterval(3599)))
        XCTAssertFalse(w.isFresh(now.addingTimeInterval(3600)))
        XCTAssertTrue(w.isUsable(now.addingTimeInterval(2.9 * 3600)))
        XCTAssertFalse(w.isUsable(now.addingTimeInterval(3 * 3600)))
        XCTAssertFalse(w.isUsable(now.addingTimeInterval(-60))) // Uhr zurückgestellt
    }

    func testStoredOnlyWhileOn() throws {
        let s = try Store(path: ":memory:")
        XCTAssertFalse(try s.showsWeather())
        XCTAssertNil(try s.weather())
        try s.setShowsWeather(true)
        let w = HomeWeather(look: .snow, night: true, at: Date(timeIntervalSinceReferenceDate: 1000))
        try s.setWeather(w)
        XCTAssertEqual(try s.weather(), w)
        try s.setShowsWeather(false)
        XCTAssertNil(try s.weather())
    }
}
