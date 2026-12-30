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

    func testForecastSteps() {
        let start = Date(timeIntervalSinceReferenceDate: 7200)
        func at(_ hours: Double, _ look: WeatherLook, night: Bool = false) -> HomeWeather { HomeWeather(look: look, night: night, at: start.addingTimeInterval(hours * 3600)) }
        // Die laufende Stunde kommt vom aktuellen Wetter, nicht aus der Vorhersage
        let list = WeatherForecast.list(now: at(0.4, .rain), hourly: [at(0, .clear), at(1, .rain), at(2, .cloudy), at(3, .cloudy, night: true)])
        XCTAssertEqual(list.map(\.look), [.rain, .rain, .cloudy, .cloudy])
        let steps = WeatherForecast.steps(list, from: at(0.5, .rain).at)
        XCTAssertEqual(steps.map { $0.date.timeIntervalSince(start) / 3600 }, [0.5, 2, 3, 4])
        XCTAssertEqual(steps.map { $0.weather?.look }, [.rain, .cloudy, .cloudy, nil])
        XCTAssertEqual(steps.map { $0.weather?.night }, [false, false, true, nil])
        // Abgelaufen, leer oder Uhr zurückgestellt: kein Wetter
        XCTAssertEqual(WeatherForecast.steps(list, from: at(9, .rain).at).map(\.weather), [nil])
        XCTAssertEqual(WeatherForecast.steps([], from: start).map(\.weather), [nil])
        XCTAssertNil(WeatherForecast.weather(list, at: start))
        XCTAssertEqual(WeatherForecast.list(now: at(0, .rain), hourly: (1...40).map { at(Double($0), .fog) }).count, 25)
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
