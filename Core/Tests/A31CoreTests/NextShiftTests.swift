@testable import A31Core
import XCTest

final class NextShiftTests: XCTestCase {
    private func shift(_ day: DayKey, _ from: String, _ to: String, endDay: DayKey? = nil) -> ShiftTime {
        ShiftTime(start: Dates.date(day, from), end: Dates.date(endDay ?? day, to))
    }

    func testTodayUntilEndThenNext() {
        let mon = shift("2026-12-28", "06:00", "14:30"), wed = shift("2026-12-30", "13:30", "20:15")
        let all = [wed, mon]
        XCTAssertEqual(NextShift.state(all, at: Dates.date("2026-12-27", "23:59")), .later(mon))
        XCTAssertEqual(NextShift.state(all, at: Dates.date("2026-12-28", "00:00")), .today(mon))
        XCTAssertEqual(NextShift.state(all, at: Dates.date("2026-12-28", "14:29")), .today(mon))
        XCTAssertEqual(NextShift.state(all, at: Dates.date("2026-12-28", "14:30")), .later(wed))
        XCTAssertEqual(NextShift.state(all, at: Dates.date("2026-12-31", "08:00")), .none)
    }

    func testRunningOverMidnightStaysToday() {
        let night = shift("2026-12-28", "22:00", "06:00", endDay: "2026-12-29")
        XCTAssertEqual(NextShift.state([night], at: Dates.date("2026-12-29", "03:00")), .today(night))
    }

    func testStepsOnlyWhereDisplayChanges() {
        let mon = shift("2026-12-28", "06:00", "14:30"), wed = shift("2026-12-30", "13:30", "20:15")
        let now = Dates.date("2026-12-26", "10:00")
        XCTAssertEqual(NextShift.steps([mon, wed], from: now), [
            .init(date: now, state: .later(mon), following: [wed]),
            .init(date: Dates.date("2026-12-28", "00:00"), state: .today(mon), following: [wed]),
            .init(date: Dates.date("2026-12-28", "14:30"), state: .later(wed)),
            .init(date: Dates.date("2026-12-30", "00:00"), state: .today(wed)),
            .init(date: Dates.date("2026-12-30", "20:15"), state: .none),
        ])
        XCTAssertEqual(NextShift.steps([], from: now), [.init(date: now, state: .none)])
    }

    func testUpcomingSkipsCancelledOffAndSick() {
        func plan(_ id: String, _ day: DayKey, _ status: PlanShift.Status = .planned) -> PlanShift {
            PlanShift(id: id, start: Dates.date(day, "06:00"), end: Dates.date(day, "14:00"), status: status)
        }
        func off(_ p: PlanShift, sick: Bool) -> OwnShift {
            OwnShift(id: "o" + p.id, kind: .off, start: p.start, end: p.end, isSick: sick, base: .init(id: p.id, start: p.start, end: p.end))
        }
        let past = plan("a", "2026-12-20"), cancelled = plan("b", "2026-12-28", .cancelled)
        let free = plan("c", "2026-12-29"), sick = plan("d", "2026-12-30"), valid = plan("e", "2026-12-31")
        let merged = ShiftMerge.merge(plan: [past, cancelled, free, sick, valid], own: [off(free, sick: false), off(sick, sick: true)]).shifts
        XCTAssertEqual(NextShift.upcoming(merged, now: Dates.date("2026-12-26", "10:00")), [ShiftTime(start: valid.start, end: valid.end)])
    }

    func testDayOffMotifExcludesSicknessCancellationsAndConflicts() {
        let start = Dates.date("2026-12-29", "06:00")
        let end = Dates.date("2026-12-29", "14:00")
        var entry = OwnShift(id: "o", kind: .off, start: start, end: end, base: nil)
        let conflict = Shift.Conflict(planShiftId: "p", start: start, end: end, cancelled: false)
        XCTAssertEqual(Shift(own: entry, plan: nil, conflict: nil).motif, .dayOff)
        XCTAssertNil(Shift(own: entry, plan: nil, conflict: conflict).motif)
        entry.isSick = true
        XCTAssertNil(Shift(own: entry, plan: nil, conflict: nil).motif)
        let cancelled = PlanShift(id: "p", start: start, end: end, status: .cancelled)
        XCTAssertNil(Shift(plan: cancelled).motif)
    }

    func testMotifByLocalStartTime() {
        let cases: [(String, Shift.Motif)] = [
            ("04:59", .night), ("05:00", .morning), ("11:59", .morning),
            ("12:00", .daytime), ("19:59", .daytime), ("20:00", .night)
        ]
        for (time, motif) in cases {
            let start = Dates.date("2026-12-29", time)
            let shift = PlanShift(id: "p", start: start, end: start.addingTimeInterval(8 * Dates.hour))
            XCTAssertEqual(Shift(plan: shift).motif, motif, time)
        }
    }

    func testShortDate() {
        XCTAssertEqual(Dates.dayMonthShort("2026-12-28"), "28. Dez.")
        XCTAssertEqual(Dates.dayMonthShort("2026-03-01"), "1. März")
        XCTAssertEqual(Dates.dayMonthShort("2026-05-04"), "4. Mai")
        XCTAssertEqual(Dates.dayMonthShort("2026-09-04"), "4. Sept.")
    }

    func testFollowingListsThreeShiftsAfterNext() {
        let all = ["2026-12-28", "2026-12-29", "2026-12-30", "2026-12-31", "2027-01-02"].map { shift($0, "06:00", "14:00") }
        XCTAssertEqual(NextShift.following(all.reversed(), at: Dates.date("2026-12-28", "10:00")), Array(all[1...3]))
        XCTAssertEqual(NextShift.following(all, at: Dates.date("2026-12-28", "14:00")), Array(all[2...4]))
        XCTAssertEqual(NextShift.following([all[0]], at: Dates.date("2026-12-28", "10:00")), [])
    }

    func testCountdownStartsTwoHoursBefore() {
        let mon = shift("2026-12-28", "06:00", "14:00"), tue = shift("2026-12-29", "06:00", "14:00")
        XCTAssertEqual(ShiftCountdown.plan([tue, mon], now: Dates.date("2026-12-28", "03:59")), [
            .init(shift: mon, showAt: Dates.date("2026-12-28", "04:00")), .init(shift: tue, showAt: Dates.date("2026-12-29", "04:00")),
        ])
        XCTAssertNil(ShiftCountdown.plan([mon], now: Dates.date("2026-12-28", "04:00"))[0].showAt)
        XCTAssertEqual(ShiftCountdown.plan([mon, tue], now: Dates.date("2026-12-28", "06:00")).map(\.shift), [tue])
        XCTAssertEqual(ShiftCountdown.plan([mon, tue], now: Dates.date("2026-12-26", "06:00"), limit: 1).count, 1)
    }
}
