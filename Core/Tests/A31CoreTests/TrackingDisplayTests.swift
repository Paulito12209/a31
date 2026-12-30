@testable import A31Core
import XCTest

final class TrackingDisplayTests: XCTestCase {
    private let day = "2026-12-28"
    private func at(_ t: String) -> Date { Dates.date(day, t) }
    private func state(_ e: [(TimeEventType, String)]) -> TrackingState {
        TrackingState(events: e.enumerated().map { TimeEvent(id: "\($0.offset)", type: $0.element.0, at: at($0.element.1)) })
    }

    func testWorkingCountsPureWorkTime() {
        let s = state([(.shiftStart, "06:00"), (.breakStart, "10:00"), (.breakEnd, "10:30")])
        let d = TrackingDisplay.running(s, plannedEnd: at("14:30"), now: at("11:00"))
        XCTAssertEqual(d?.phase, .working)
        XCTAssertEqual(d?.since, at("06:00"))
        XCTAssertEqual(d?.countFrom, at("06:30"))
        XCTAssertEqual(d?.fullAt, at("14:30"))
        XCTAssertEqual(d, TrackingDisplay.running(s, plannedEnd: at("14:30"), now: at("12:00"))) // bleibt gleich, solange nichts passiert
        XCTAssertEqual(d?.actions, [.startBreak, .endShift])
    }

    func testWithoutPlanRingTakesEightHours() {
        XCTAssertEqual(TrackingDisplay.running(state([(.shiftStart, "06:00")]), plannedEnd: nil, now: at("07:00"))?.fullAt, at("14:00"))
    }

    func testBreak() {
        let d = TrackingDisplay.running(state([(.shiftStart, "06:00"), (.breakStart, "10:15")]), plannedEnd: at("14:30"), now: at("10:20"))
        XCTAssertEqual(d?.phase, .onBreak)
        XCTAssertEqual(d?.countFrom, at("10:15"))
        XCTAssertEqual(d?.fullAt, at("10:45"))
        XCTAssertEqual(d?.actions, [.endBreak, .endShift])
    }

    func testFinishedOnlyShortlyAfterwards() {
        let s = state([(.shiftStart, "06:00"), (.breakStart, "10:00"), (.breakEnd, "10:30"), (.shiftEnd, "14:30")])
        XCTAssertNil(TrackingDisplay.running(s, plannedEnd: nil, now: at("14:31")))
        let d = TrackingDisplay.finished(s, now: at("14:31"))
        XCTAssertEqual(d?.worked, 8 * Dates.hour)
        XCTAssertEqual(d?.breaks, 30 * Dates.minute)
        XCTAssertNil(TrackingDisplay.finished(s, now: at("14:36")))
        XCTAssertNil(TrackingDisplay.finished(TrackingState(), now: at("14:36")))
    }

    func testClock() {
        XCTAssertEqual(TrackingState().clock(at("11:00")), "0:00")
        XCTAssertEqual(state([(.shiftStart, "06:00")]).clock(at("07:05").addingTimeInterval(9)), "1:05:09")
        XCTAssertEqual(state([(.shiftStart, "06:00"), (.breakStart, "10:00")]).clock(at("10:12")), "0:12:00")
        XCTAssertEqual(state([(.shiftStart, "06:00"), (.breakStart, "10:00"), (.breakEnd, "10:30")]).clock(at("11:00")), "4:30:00")
        XCTAssertEqual(state([(.shiftStart, "06:00"), (.shiftEnd, "14:00")]).clock(at("15:00")), "0:00")
    }

    func testButtonAddresses() {
        for a in [TrackingAction.startShift, .startBreak, .endBreak, .endShift] { XCTAssertEqual(TrackingAction(url: a.url), a) }
        XCTAssertNil(TrackingAction(url: URL(string: "a31://zeiten/loeschen")!))
        XCTAssertNil(TrackingAction(url: URL(string: "https://zeiten/endShift")!))
    }
}
