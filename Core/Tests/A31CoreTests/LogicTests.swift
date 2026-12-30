import XCTest
@testable import A31Core

func iso(_ s: String) -> Date { Dates.parseISO(s)! }

final class DatesTests: XCTestCase {
    func testBerlinTime() {
        XCTAssertEqual(Dates.time(iso("2026-11-18T12:00:00Z")), "13:00")
        XCTAssertEqual(Dates.time(iso("2026-07-01T12:00:00Z")), "14:00")
        XCTAssertEqual(Dates.dayKey(iso("2026-11-18T23:30:00Z")), "2026-11-19")
        XCTAssertEqual(Dates.iso(Dates.date("2026-11-18", "13:00")), "2026-11-18T12:00:00.000Z")
        XCTAssertEqual(Dates.iso(Dates.date("2026-03-29", "09:00")), "2026-03-29T07:00:00.000Z") // Sommerzeit
        XCTAssertEqual(Dates.iso(Dates.date("2026-10-25", "09:00")), "2026-10-25T08:00:00.000Z") // Winterzeit
    }

    func testIsoRoundTripKeepsMilliseconds() {
        for s in ["2026-11-18T12:00:00.000Z", "2026-11-18T12:00:00.007Z", "2026-11-18T12:00:59.999Z"] { XCTAssertEqual(Dates.iso(iso(s)), s) }
        XCTAssertEqual(Dates.iso(iso("2026-11-18T12:00:00Z")), "2026-11-18T12:00:00.000Z")
        XCTAssertNil(Dates.parseISO("gestern"))
    }

    func testCalendar() {
        XCTAssertEqual(Dates.week(of: "2026-11-18"), ["2026-11-16", "2026-11-17", "2026-11-18", "2026-11-19", "2026-11-20", "2026-11-21", "2026-11-22"])
        XCTAssertEqual(Dates.monday(of: "2026-12-27", movedBy: 1), "2026-12-28") // Sonntag → gleich der nächste Tag
        XCTAssertEqual(Dates.monday(of: "2026-12-30", movedBy: 1), "2027-01-04")
        XCTAssertEqual(Dates.monday(of: "2026-12-27", movedBy: -1), "2026-12-14")
        XCTAssertEqual(Dates.addDays("2026-11-30", 1), "2026-12-01")
        XCTAssertEqual(Dates.addDays("2026-03-01", -1), "2026-02-28")
        XCTAssertEqual(Dates.isoWeek("2026-11-23"), 48)
        XCTAssertEqual(Dates.isoWeek("2026-12-28"), 53)
        XCTAssertEqual(Dates.isoWeek("2027-01-04"), 1)
        XCTAssertEqual(Dates.weekLabel("2026-11-23"), "KW 48 · 23.–28.11.")
        XCTAssertEqual(Dates.weekLabel("2026-11-30"), "KW 49 · 30.11.–05.12.")
        XCTAssertEqual(Dates.weekRelativeLabel(0), "Diese Woche")
        XCTAssertEqual(Dates.weekRelativeLabel(4), "In 4 Wochen")
        XCTAssertEqual(Dates.weekRelativeLabel(-3), "Vor 3 Wochen")
    }

    func testTexts() {
        let now = iso("2026-11-18T10:00:00Z")
        XCTAssertEqual(Dates.dayHeading("2026-11-18", now: now), "Heute, 18. November")
        XCTAssertEqual(Dates.dayHeading("2026-11-17", now: now), "Gestern, 17. November")
        XCTAssertEqual(Dates.dayHeading("2026-11-16", now: now), "Montag, 16. November")
        XCTAssertEqual(Dates.dayName("2026-12-28", today: "2026-12-28"), "Heute")
        XCTAssertEqual(Dates.dayName("2026-12-27", today: "2026-12-28"), "Gestern")
        XCTAssertEqual(Dates.dayName("2027-01-01", today: "2026-12-31"), "Morgen")
        XCTAssertEqual(Dates.dayName("2026-12-30", today: "2026-12-28"), "Mittwoch")
        XCTAssertEqual(Dates.weekdayDayMonth("2026-12-31"), "Do, 31. Dez.")
        XCTAssertEqual(Dates.hm(3 * 3600 + 28 * 60), "3:28")
        XCTAssertEqual(Dates.hm(1200), "0:20")
        XCTAssertEqual(Dates.hm(-1200), "−0:20")
        XCTAssertEqual(Dates.hoursDecimal(8 * 3600), "8,0 h")
        XCTAssertEqual(Dates.countdown(2 * 3600 + 900), "2 h 15")
        XCTAssertEqual(Dates.countdown(2700), "45 min")
        XCTAssertEqual(Dates.countdown(86_400 * 3), "3 Tage")
        XCTAssertEqual(Dates.shortDateTime(iso("2026-11-18T13:20:00Z")), "Mi 18.11. · 14:20")
    }
}

final class TimeTrackingTests: XCTestCase {
    let base = iso("2026-11-18T12:00:00Z")
    var seq = 0
    func ev(_ t: TimeEventType, _ min: Double, id: String? = nil, source: String = "app", replaces: String? = nil, deleted: Bool = false) -> TimeEvent {
        seq += 1
        return TimeEvent(id: id ?? String(format: "e%03d", seq), type: t, at: base.addingTimeInterval(min * 60), source: source, replacesId: replaces, deletedAt: deleted ? base : nil)
    }
    func at(_ min: Double) -> Date { base.addingTimeInterval(min * 60) }

    func testWorkIsEndMinusStartMinusBreaks() {
        let s = TrackingState(events: [ev(.shiftStart, 0), ev(.breakStart, 180), ev(.breakEnd, 210), ev(.breakStart, 360), ev(.breakEnd, 375), ev(.shiftEnd, 510)])
        XCTAssertEqual(s.status, .free)
        XCTAssertEqual(s.sessions[0].breakDuration(base), 45 * 60)
        XCTAssertEqual(s.sessions[0].workDuration(base), 465 * 60)
    }

    func testRunningBreakEndsWithShift() {
        let s = TrackingState(events: [ev(.shiftStart, 0), ev(.breakStart, 240), ev(.shiftEnd, 270)])
        XCTAssertEqual(s.sessions[0].breaks[0].end, at(270))
        XCTAssertEqual(s.sessions[0].workDuration(base), 240 * 60)
    }

    func testRunning() {
        let s = TrackingState(events: [ev(.shiftStart, 0), ev(.breakStart, 120)])
        XCTAssertEqual(s.status, .onBreak)
        XCTAssertEqual(s.since, base)
        XCTAssertEqual(s.breakSince, at(120))
        XCTAssertEqual(s.sessions[0].breakDuration(at(150)), 1800)
        XCTAssertEqual(s.sessions[0].workDuration(at(150)), 7200)
        XCTAssertEqual(s.sessions[0].workDuration(at(-60)), 0)
    }

    func testDateGroups() {
        let items = ["2026-11-17a", "2026-11-18a", "2026-11-17b"]
        let newest = DateGroup.by(items) { String($0.prefix(10)) }
        XCTAssertEqual(newest.map(\.id), ["2026-11-18", "2026-11-17"])
        XCTAssertEqual(newest[1].items, ["2026-11-17a", "2026-11-17b"])
        XCTAssertEqual(DateGroup.by(items, oldestFirst: true) { String($0.prefix(10)) }.map(\.id), ["2026-11-17", "2026-11-18"])
    }

    func testSummary() {
        let d = 24.0 * 60
        let s = TrackingState(events: [ev(.shiftStart, 0), ev(.shiftEnd, 60), ev(.shiftStart, d), ev(.breakStart, d + 60), ev(.breakEnd, d + 90), ev(.shiftEnd, d + 180)])
        XCTAssertEqual(s.summary(from: base, to: at(2 * d), now: at(3 * d)), .init(worked: 210 * 60, breaks: 1800, sessions: 2))
        XCTAssertEqual(s.summary(from: base, to: at(d), now: base).worked, 3600)
    }

    func testEndInBreakAtSameMinuteIndependentOfId() {
        let s = TrackingState(events: [ev(.shiftStart, 0), ev(.breakStart, 240), ev(.shiftEnd, 300, id: "a"), ev(.breakEnd, 300, id: "z")])
        XCTAssertEqual(s.status, .free)
        XCTAssertEqual(s.ignoredEventIds, [])
        XCTAssertEqual(s.sessions[0].workDuration(base), 4 * 3600)
    }

    func testActions() {
        XCTAssertEqual(TrackingState.allowed(.working), [.startBreak, .endShift])
        XCTAssertEqual(TrackingState.events(for: .endShift, in: .onBreak), [.breakEnd, .shiftEnd])
        XCTAssertNil(TrackingState.events(for: .startBreak, in: .free))
        XCTAssertNil(TrackingState.events(for: .startShift, in: .working))
    }

    func testCorrectionsAndStrayEvents() {
        let start = ev(.shiftStart, 0), end = ev(.shiftEnd, 600)
        let fix = ev(.shiftEnd, 480, source: "manual", replaces: end.id)
        let s = TrackingState(events: [start, end, fix])
        XCTAssertEqual(s.sessions[0].workDuration(base), 8 * 3600)
        XCTAssertTrue(s.sessions[0].hasManualEvents)
        let stray = ev(.breakStart, -10), double = ev(.shiftStart, 30)
        XCTAssertEqual(TrackingState(events: [stray, start, double, end]).ignoredEventIds, [stray.id, double.id])
        XCTAssertEqual(TrackingState(events: [start, ev(.breakStart, 60, deleted: true), end]).sessions[0].breakDuration(base), 0)
    }

    func testHints() {
        let short = TrackingState(events: [ev(.shiftStart, 0), ev(.breakStart, 60), ev(.breakEnd, 75)])
        XCTAssertEqual(short.hints(at(375)), [.breakReminder(worked: 21_600)])
        XCTAssertEqual(short.hints(at(300)), [])
        let ok = TrackingState(events: [ev(.shiftStart, 0), ev(.breakStart, 60), ev(.breakEnd, 120)])
        XCTAssertEqual(ok.hints(at(420)), [])
        XCTAssertEqual(ok.hints(at(720)), [.longRunning(43_200)])
        XCTAssertEqual(TrackingState().hints(base), [])
    }

    func testReport() {
        let e = [
            TimeEvent(id: "1", type: .shiftStart, at: iso("2026-10-31T12:00:00Z")), TimeEvent(id: "2", type: .breakStart, at: iso("2026-10-31T16:00:00Z")),
            TimeEvent(id: "3", type: .breakEnd, at: iso("2026-10-31T16:30:00Z")), TimeEvent(id: "4", type: .shiftEnd, at: iso("2026-10-31T20:30:00Z")),
            TimeEvent(id: "5", type: .shiftStart, at: iso("2026-11-03T05:00:00Z"), source: "manual"), TimeEvent(id: "6", type: .shiftEnd, at: iso("2026-11-03T13:15:00Z")),
            TimeEvent(id: "7", type: .shiftStart, at: iso("2026-11-04T05:00:00Z")),
        ]
        let now = iso("2026-11-04T08:00:00Z")
        let r = TimesReport(events: e, now: now)
        XCTAssertEqual(r.months.map(\.title), ["Oktober 2026", "November 2026"])
        XCTAssertEqual(r.months[0].rows[0], .init(date: "Sa 31.10.", start: "13:00", end: "21:30", breaks: 1800, work: 8 * 3600, manual: false))
        XCTAssertTrue(r.months[1].rows[0].manual)
        XCTAssertNil(r.months[1].rows[1].work)
        XCTAssertEqual(r.work, 16.25 * 3600)
        let html = r.html(appName: "A31", exportedAt: now)
        for part in ["16:15 h", "Summe November 2026", "läuft", "* nachgetragen oder korrigiert", "keine offizielle Arbeitszeiterfassung"] { XCTAssertTrue(html.contains(part), part) }
        XCTAssertTrue(TimesReport(events: [], now: now).html(appName: "A31", exportedAt: now).contains("Noch keine Zeiten"))
    }
}

final class ShiftMergeTests: XCTestCase {
    func t(_ s: String, _ day: String = "2026-11-21") -> Date { iso("\(day)T\(s):00Z") }
    func plan(_ a: String, _ b: String, _ st: PlanShift.Status = .planned) -> PlanShift { PlanShift(id: "p1", start: t(a), end: t(b), status: st) }
    func own(_ k: OwnShift.Kind, _ a: String, _ b: String, sick: Bool = false, from: String? = nil, based: Bool = true) -> OwnShift {
        OwnShift(id: "o1", kind: k, start: t(a), end: t(b), isSick: sick, sickFrom: from.map { t($0) }, base: based && k != .added ? .init(id: "p1", start: t("06:00"), end: t("14:00")) : nil)
    }
    func one(_ p: [PlanShift], _ o: OwnShift, line: UInt = #line) -> Shift {
        let r = ShiftMerge.merge(plan: p, own: [o])
        XCTAssertEqual(r.shifts.count, 1, line: line)
        XCTAssertEqual(r.obsolete, [], line: line)
        return r.shifts[0]
    }

    func testChangedAndOff() {
        XCTAssertEqual(ShiftMerge.merge(plan: [plan("06:00", "14:00")], own: []).shifts.map(\.id), ["p1"])
        let c = one([plan("06:00", "14:00")], own(.changed, "08:00", "16:00"))
        XCTAssertEqual(c.start, t("08:00"))
        XCTAssertEqual(c.plan?.start, t("06:00"))
        XCTAssertNil(c.conflict)
        XCTAssertTrue(one([plan("06:00", "14:00")], own(.off, "06:00", "14:00")).isCancelled)
        let moved = one([plan("07:00", "15:00", .changed)], own(.changed, "08:00", "16:00"))
        XCTAssertEqual(moved.conflict, .init(planShiftId: "p1", start: t("07:00"), end: t("15:00"), cancelled: false))
        XCTAssertEqual(one([plan("06:00", "14:00", .cancelled)], own(.changed, "08:00", "16:00")).conflict?.cancelled, true)
    }

    func testObsolete() {
        XCTAssertEqual(ShiftMerge.merge(plan: [plan("08:00", "16:00")], own: [own(.changed, "08:00", "16:00")]).obsolete, ["o1"])
        XCTAssertEqual(ShiftMerge.merge(plan: [plan("06:00", "14:00", .cancelled)], own: [own(.off, "06:00", "14:00")]).obsolete, ["o1"])
        XCTAssertEqual(ShiftMerge.merge(plan: [plan("13:15", "21:10")], own: [own(.added, "13:15", "21:10")]).obsolete, ["o1"])
    }

    func testAddedClash() {
        XCTAssertEqual(one([plan("12:00", "20:00")], own(.added, "13:15", "21:10")).conflict?.start, t("12:00"))
        let r = ShiftMerge.merge(plan: [plan("06:00", "14:00")], own: [OwnShift(id: "o1", kind: .added, start: t("06:00", "2026-11-22"), end: t("14:00", "2026-11-22"))])
        XCTAssertEqual(r.shifts.map(\.id), ["p1", "o1"])
    }

    func testMissingPlanShift() {
        XCTAssertEqual(one([], own(.changed, "08:00", "16:00")).id, "o1")
        XCTAssertEqual(ShiftMerge.merge(plan: [], own: [own(.off, "06:00", "14:00")]).shifts, [])
    }

    func testSick() {
        XCTAssertTrue(one([plan("06:00", "14:00")], own(.off, "06:00", "14:00", sick: true)).isCancelled)
        XCTAssertNil(one([plan("06:00", "14:00", .cancelled)], own(.off, "06:00", "14:00", sick: true)).conflict)
        XCTAssertNotNil(one([plan("10:00", "18:00")], own(.off, "06:00", "14:00", sick: true)).conflict)
        XCTAssertTrue(one([plan("13:15", "21:10")], own(.added, "13:15", "21:10", sick: true)).isCancelled)
        let part = one([plan("06:00", "14:00")], own(.changed, "06:00", "14:00", sick: true, from: "11:00"))
        XCTAssertFalse(part.isCancelled)
        XCTAssertEqual(part.end, t("11:00"))
        XCTAssertEqual(part.fullEnd, t("14:00"))
        let outside = one([], own(.added, "13:15", "21:10", sick: true, from: "22:00"))
        XCTAssertEqual(outside.end, t("21:10"))
        XCTAssertNil(outside.sick)
    }

    func testValidation() {
        XCTAssertNotNil(ShiftMerge.validate(start: t("10:00"), end: t("09:00")))
        XCTAssertNotNil(ShiftMerge.validate(start: t("00:00"), end: t("17:00")))
        XCTAssertNil(ShiftMerge.validate(start: t("06:00"), end: t("14:00")))
        XCTAssertNil(ShiftMerge.validateSick(start: t("06:00"), end: t("14:00"), from: t("11:00")))
        XCTAssertNotNil(ShiftMerge.validateSick(start: t("06:00"), end: t("14:00"), from: t("06:00")))
        XCTAssertNotNil(ShiftMerge.validateSick(start: t("06:00"), end: t("14:00"), from: t("14:00")))
    }
}

final class ReminderTests: XCTestCase {
    let now = iso("2026-11-19T08:00:00Z")
    func shift(_ id: String, _ a: String, _ b: String, v: Int = 1, _ s: PlanShift.Status = .planned) -> Shift { Shift(plan: PlanShift(id: id, start: iso(a), end: iso(b), status: s, version: v)) }
    lazy var a = shift("a", "2026-11-19T15:00:00Z", "2026-11-19T21:00:00Z")
    lazy var b = shift("b", "2026-11-21T08:00:00Z", "2026-11-21T17:00:00Z")
    let set = ReminderSetting()
    var existing: [Reminders.Scheduled] { [.init(id: "shift-a-v1", fireAt: iso("2026-11-19T13:00:00Z"), asAlarm: false)] }

    func testPlan() {
        let far = shift("far", "2026-12-10T08:00:00Z", "2026-12-10T16:00:00Z")
        let p = Reminders.plan(shifts: [a, b, far], existing: [], setting: set, now: now)
        XCTAssertEqual(p.schedule.map(\.id), ["shift-a-v1", "shift-b-v1"])
        XCTAssertEqual(p.schedule[0].fireAt, iso("2026-11-19T13:00:00Z"))
        XCTAssertEqual(Reminders.plan(shifts: [a], existing: existing, setting: set, now: now), .init(cancel: [], schedule: []))
    }

    func testChanges() {
        let moved = Reminders.plan(shifts: [shift("a", "2026-11-19T16:00:00Z", "2026-11-19T21:00:00Z", v: 2)], existing: existing, setting: set, now: now)
        XCTAssertEqual(moved.cancel, ["shift-a-v1"])
        XCTAssertEqual(moved.schedule.map(\.id), ["shift-a-v2"])
        let gone = Reminders.plan(shifts: [shift("a", "2026-11-19T15:00:00Z", "2026-11-19T21:00:00Z", .cancelled)], existing: existing, setting: set, now: now)
        XCTAssertEqual(gone, .init(cancel: ["shift-a-v1"], schedule: []))
        XCTAssertEqual(Reminders.plan(shifts: [a], existing: existing, setting: .init(leadMinutes: 60), now: now).schedule[0].fireAt, iso("2026-11-19T14:00:00Z"))
        XCTAssertTrue(Reminders.plan(shifts: [a], existing: existing, setting: .init(asAlarm: true), now: now).schedule[0].asAlarm)
        let off = Reminders.plan(shifts: [a], existing: existing + [.init(id: "other", fireAt: nil, asAlarm: false)], setting: .init(enabled: false), now: now)
        XCTAssertEqual(off, .init(cancel: ["shift-a-v1"], schedule: []))
    }

    func testLimits() {
        XCTAssertEqual(Reminders.plan(shifts: [shift("s", "2026-11-19T09:00:00Z", "2026-11-19T17:00:00Z")], existing: [], setting: set, now: now).schedule, [])
        XCTAssertEqual(Reminders.plan(shifts: [b], existing: [], setting: .init(leadMinutes: 2000), now: now).schedule[0].fireAt, b.start.addingTimeInterval(-12 * 3600))
        XCTAssertEqual(Reminders.body(start: a.start, end: a.end, fireAt: now), "Du hast heute Schicht von 16:00 bis 22:00 Uhr.")
        XCTAssertEqual(Reminders.body(start: b.start, end: b.end, fireAt: iso("2026-11-20T20:00:00Z")), "Du hast morgen Schicht von 09:00 bis 18:00 Uhr.")
        XCTAssertEqual(Reminders.body(start: b.start, end: b.end, fireAt: now), "Du hast am Samstag, 21.11. Schicht von 09:00 bis 18:00 Uhr.")
    }
}

final class WakeupTests: XCTestCase {
    let now = iso("2026-11-19T08:00:00Z")
    func shift(_ a: String, _ s: PlanShift.Status = .planned) -> Shift { Shift(plan: PlanShift(id: a, start: iso(a), end: iso(a).addingTimeInterval(8 * 3600), status: s, version: 1)) }
    func plan(_ s: [Shift], _ existing: [UUID] = [], wakes: Bool = true, lead: Int = 90) -> Wakeups.Plan {
        Wakeups.plan(shifts: s, existing: existing, setting: .init(wakes: wakes, wakeLeadMinutes: lead), now: now)
    }

    func testPlan() {
        let a = shift("2026-11-20T05:00:00Z"), far = shift("2026-12-10T05:00:00Z"), soon = shift("2026-11-19T09:00:00Z")
        let p = plan([a, far, soon, shift("2026-11-21T05:00:00Z", .cancelled)])
        XCTAssertEqual(p.schedule.map(\.fireAt), [iso("2026-11-20T03:30:00Z")])
        XCTAssertEqual(p.schedule[0].title, "Schicht um 06:00 Uhr")
        let id = p.schedule[0].id
        // schon gestellt: nichts zu tun
        XCTAssertEqual(plan([a], [id]), .init(cancel: [], schedule: []))
        // andere Zeit, Schicht weg oder Wecker aus: der alte fällt weg
        let earlier = plan([a], [id], lead: 60)
        XCTAssertEqual(earlier.cancel, [id])
        XCTAssertEqual(earlier.schedule.map(\.fireAt), [iso("2026-11-20T04:00:00Z")])
        XCTAssertEqual(plan([], [id]), .init(cancel: [id], schedule: []))
        XCTAssertEqual(plan([a], [id], wakes: false), .init(cancel: [id], schedule: []))
        XCTAssertEqual(plan([a], wakes: false).schedule, [])
    }
}

final class NoteTests: XCTestCase {
    func testRoundTrip() {
        for t in ["", "a", "[ ] eins", "[x] eins\n[ ] zwei\n---", "x\n\n[ ] \n---\nende", "[ ] a\n\nb"] { XCTAssertEqual(NoteText.serialize(NoteText.parse(t)), t) }
        let b = NoteText.parse("Einkauf\n[ ] Milch\n[x] Brot\n---\nDanach")
        XCTAssertEqual(b.map(\.kind), [.text, .check(false), .check(true), .divider, .text])
        XCTAssertEqual(NoteText.parse("[ ] a").last?.kind, .text)
        XCTAssertEqual(NoteText.serialize(NoteText.parse("[] Kollegen fragen")), "[ ] Kollegen fragen")
        XCTAssertEqual(NoteText.plain("Titel\n[ ] Milch\n[x] Brot\n---\nEnde"), "Titel\nMilch\nBrot\nEnde")
    }

    func testTemplates() {
        let a = ShiftTemplate(id: "1", label: "Früh", slot: Slot(start: "06:00", end: "14:00"))
        let b = ShiftTemplate(id: "2", label: "Spät", slot: Slot(start: "13:15", end: "21:10"))
        let c = ShiftTemplate(id: "3", label: "spät ", slot: Slot(start: "13:30", end: "21:15"))
        XCTAssertEqual(a.title(among: [a, b, c]), "Früh")
        XCTAssertEqual(b.title(among: [a, b, c]), "Spät 13:15")
        XCTAssertNotNil(ShiftTemplate.validate(label: " ", slot: a.slot))
        XCTAssertNotNil(ShiftTemplate.validate(label: "x", slot: Slot(start: "06:00", end: "06:00")))
        XCTAssertEqual(Slot(start: "22:00", end: "02:00").dates(on: "2026-11-18").end, Dates.date("2026-11-19", "02:00"))
    }
}
