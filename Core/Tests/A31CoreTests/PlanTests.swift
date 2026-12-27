import XCTest
@testable import A31Core

/// Nachgebaute „gfos Wochenausgabe“, NUR erfundene Namen und Nummern.
/// Spalte 0 = Name, je Tag zwei Spalten (Std., Zeit), Spalte 15 = Gesamt. Kopf von Tag i bei x = 0,245 + i · 0,1.
enum Fake {
    struct Person { var name: String; var days: [(String, String)] }
    static func week(_ d: (String, String)...) -> [(String, String)] { d + Array(repeating: ("", ""), count: 7 - d.count) }
    static let none = ("", "")
    static let max = Person(name: "Mustermann, Max", days: week(("07.50", "06:00-14:00"), ("00.00", "f"), ("06.92", "13:45-21:10"), ("07.50", "ABW"), ("05.75", "12:00-18:00"), ("", "-")))
    static let erika = Person(name: "Beispiel, Erika", days: week(none, ("07.50", "06:00-14:00"), none, none, none, ("04.75", "08:00-13:00")))
    static let otto = Person(name: "Fremd, Otto", days: week(("07.50", "06:00-14:00")))

    static func cell(_ t: String, _ r: Int, _ c: Int, _ x: Double, _ y: Double, _ w: Double, _ h: Double = 0.03, span: Int = 1) -> ReaderCell {
        ReaderCell(text: t, row: r, col: c, colSpan: span, box: Box(x: x, y: y, w: w, h: h))
    }

    static func plan(_ people: [Person], monday: DayKey = "2026-11-16", period: String = "16.11.2026 - 22.11.2026", phantomAfter: Int? = nil, boxes: Bool = true) -> ReaderResult {
        var cells: [ReaderCell] = []
        for i in 0..<7 {
            let d = Dates.split(Dates.addDays(monday, i)), x = Double(i) * 0.1
            cells.append(cell("\(Dates.weekdayShort[i]) \(Dates.pad(d.d)).\(Dates.pad(d.m))", 0, 1 + 2 * i, 0.21 + x, 0.1, 0.07, span: 2))
            cells.append(cell("Std.", 1, 1 + 2 * i, 0.2 + x, 0.14, 0.04))
            cells.append(cell("Zeit", 1, 2 + 2 * i, 0.25 + x, 0.14, 0.04))
        }
        cells.append(cell("Gesamt", 0, 15, 0.92, 0.1, 0.06))
        var row = 2
        for (pi, p) in people.enumerated() {
            let y = 0.2 + Double(pi) * 0.06
            cells.append(cell("\(p.name)\n4711\(pi) (\(pi + 1))", row, 0, 0.02, y, 0.16, 0.05))
            for (i, d) in p.days.enumerated() {
                cells.append(cell(d.0, row, 1 + 2 * i, 0.2 + Double(i) * 0.1, y + 0.01, 0.04))
                cells.append(cell(d.1, row, 2 + 2 * i, 0.245 + Double(i) * 0.1, y + 0.01, 0.05))
            }
            cells.append(cell("37.50", row, 15, 0.93, y + 0.01, 0.04))
            row += 1
            if phantomAfter == pi {
                cells.append(cell("", row, 0, 0.02, y + 0.052, 0.16))
                row += 1
            }
        }
        if !boxes { for i in cells.indices { cells[i].box = nil } }
        return ReaderResult(tables: [ReaderTable(cells: cells)], fullText: "gfos Wochenausgabe\nZeitraum \(period) KW 47")
    }

    /// Nur einzelne Textzeilen (kein Raster), Blatt leicht schräg.
    static func lines(_ people: [Person] = [max, otto, erika]) -> ReaderResult {
        var r = plan(people, monday: "2026-12-21", period: "21.12.2026 - 27.12.2026")
        r.lines = r.tables[0].cells.filter { !$0.text.isEmpty }.map { c in
            var b = c.box!
            b.y += 0.035 * b.x
            b.h = 0.024
            return ReaderLine(text: String(c.text.split(separator: "\n")[0]), box: b)
        }.reversed()
        r.tables = []
        return r
    }
}

final class GfosPlanTests: XCTestCase {
    let today = "2026-11-19"
    func sheet(_ r: ReaderResult, today: DayKey? = nil) -> GfosPlan.Sheet? { try? GfosPlan.open(r, today: today ?? self.today).get() }
    func read(_ r: ReaderResult, _ name: String, today: DayKey? = nil) -> GfosPlan.Row? {
        guard let s = sheet(r, today: today), case .one(let p) = s.match(name: name) else { return nil }
        return s.shifts(of: p)
    }
    func short(_ r: GfosPlan.Row?) -> [String] { r?.shifts.map { "\($0.date) \($0.slot.start)-\($0.slot.end) \($0.check)" } ?? ["nichts"] }
    let maxShifts = ["2026-11-16 06:00-14:00 ok", "2026-11-18 13:45-21:10 ok", "2026-11-20 12:00-18:00 ok"]
    let erikaShifts = ["2026-11-17 06:00-14:00 ok", "2026-11-21 08:00-13:00 ok"]

    func testReadsOwnRow() {
        let r = Fake.plan([Fake.otto, Fake.max, Fake.erika])
        XCTAssertEqual(sheet(r)?.reading.weekStart, "2026-11-16")
        XCTAssertEqual(sheet(r)?.reading.people.map(\.name), ["Fremd, Otto", "Mustermann, Max", "Beispiel, Erika"])
        XCTAssertEqual(short(read(r, "Max Mustermann")), maxShifts)
        XCTAssertEqual(short(read(r, "Erika Beispiel")), erikaShifts)
        XCTAssertEqual(short(read(r, "max")), maxShifts) // Vorname reicht, wenn er eindeutig ist
    }

    func testNames() {
        XCTAssertGreaterThan(NameMatch.score("Max Mustermann", "ustermann, Max\n47110 (1)"), 0)
        XCTAssertEqual(NameMatch.score("Max Mustermann", "Mustermann, M."), 0)
        XCTAssertGreaterThan(NameMatch.score("Mustermann", "Mustermann, Max"), 0)
        XCTAssertEqual(NameMatch.score("Anna Weber", "Hanna Weber"), 0)
        XCTAssertGreaterThan(NameMatch.score("Erika Beispiel", "eispiel, Erika\n00825826 [20]"), 0)
        XCTAssertEqual(NameMatch.score("Max Mustermann", "Mustermann, Max"), NameMatch.score("Mustermann Max", "Mustermann, Max"))
        XCTAssertGreaterThan(NameMatch.score("Müller Jörg", "Muller, Jorg"), 0)
        let twins = Fake.plan([Fake.max, .init(name: "Fremd, Max", days: Fake.otto.days)])
        guard case .several(let p)? = sheet(twins)?.match(name: "Max") else { return XCTFail("nicht geraten") }
        XCTAssertEqual(p.count, 2)
        XCTAssertEqual(sheet(twins)?.match(name: "Unbekannt"), GfosPlan.Match.none)
    }

    func testNameRightOfMonday() {
        var r = Fake.plan([Fake.max, Fake.erika])
        let i = r.tables[0].cells.firstIndex { $0.text.hasPrefix("Mustermann") }!
        r.tables[0].cells[i].box!.x = 0.19
        r.tables[0].cells[i].box!.w = 0.1
        XCTAssertEqual(short(read(r, "Max Mustermann")), maxShifts)
    }

    func testHoursCheck() {
        let p = Fake.Person(name: "Mustermann, Max", days: Fake.week(("07.50", "08:00-14:00"), ("", "06:00-14:00")))
        XCTAssertEqual(read(Fake.plan([p]), "Max")?.shifts.map(\.check), [.unsure, .unchecked])
        for (s, e, h) in [("06:00", "14:00", 7.5), ("13:45", "21:10", 6.92), ("12:00", "18:00", 5.75), ("22:00", "02:00", 3.75), ("12:00", "18:15", 6), ("06:00", "13:00", 6.5)] {
            XCTAssertEqual(GfosPlan.expectedHours(Slot(start: s, end: e)), h, accuracy: 0.01)
        }
    }

    func testPhantomRowsAndMergedCells() {
        var r = Fake.plan([Fake.max, Fake.erika], phantomAfter: 0)
        let row = r.tables[0].cells.first { $0.text.hasPrefix("Beispiel") }!.row
        let std = r.tables[0].cells.firstIndex { $0.row == row && $0.col == 3 }!
        r.tables[0].cells[std].text = "07.50 06:00-14:00g"
        r.tables[0].cells[std].col = 9
        r.tables[0].cells[std].box!.w = 0.1
        r.tables[0].cells.removeAll { $0.row == row && $0.col == 4 }
        XCTAssertEqual(short(read(r, "Erika Beispiel")), erikaShifts)
        XCTAssertEqual(short(read(r, "Max Mustermann")), maxShifts)
        // Zeit in einer eigenen Zeile, aber auf Höhe des Namens
        var s = Fake.plan([Fake.max])
        s.tables[0].cells[s.tables[0].cells.firstIndex { $0.text == "06:00-14:00" }!].row = 9
        XCTAssertEqual(short(read(s, "Max")), maxShifts)
    }

    func testDates() {
        let p = Fake.Person(name: "Mustermann, Max", days: Fake.week(Fake.none, Fake.none, Fake.none, ("07.50", "06:00-14:00"), ("07.50", "06:00-14:00")))
        XCTAssertEqual(read(Fake.plan([p], monday: "2026-12-28", period: "28.12.2026 - 03.01.2027"), "Max")?.shifts.map(\.date), ["2026-12-31", "2027-01-01"])
        XCTAssertEqual(sheet(Fake.plan([Fake.max], period: ""))?.reading.weekStart, "2026-11-16")
    }

    func testWithoutBoxes() { XCTAssertEqual(short(read(Fake.plan([Fake.otto, Fake.max, Fake.erika], boxes: false), "Max Mustermann")), maxShifts) }

    func testNotAPlan() {
        XCTAssertEqual(GfosPlan.open(ReaderResult(tables: [], fullText: "Einkaufsliste"), today: today).failure, .notAPlan)
    }

    func testExtraCodeAndMissingTime() {
        let p = Fake.Person(name: "Mustermann, Max", days: Fake.week(("06.75", "06:00-13:15\n000042"), ("07.50", ""), ("04.50", "XYZ"), ("", "6-1000")))
        let r = read(Fake.plan([p]), "Max")
        XCTAssertEqual(short(r), ["2026-11-16 06:00-13:15 ok"])
        XCTAssertEqual(r?.warnings.count, 2)
        XCTAssertTrue(r?.warnings[0].contains("000042") ?? false)
        XCTAssertTrue(r?.warnings[1].hasPrefix("Dienstag: Stunden ohne Uhrzeit") ?? false)
    }

    func testHoursOnSlantedColumnBorder() {
        var r = Fake.plan([.init(name: "Mustermann, Max", days: Fake.week(("04.50", "XYZ"), ("07.50", "06:00-14:00")))])
        r.tables[0].cells[r.tables[0].cells.firstIndex { $0.text == "07.50" }!].box!.x = 0.27
        XCTAssertEqual(short(read(r, "Max")), ["2026-11-17 06:00-14:00 ok"])
        XCTAssertEqual(read(r, "Max")?.warnings, [])
    }

    func testFragmentTableDoesNotWin() {
        var r = Fake.plan([Fake.max, Fake.erika])
        r.tables.insert(ReaderTable(cells: r.tables[0].cells.filter { $0.row == 0 }), at: 0)
        for i in r.tables[1].cells.indices where r.tables[1].cells[i].row == 0 { r.tables[1].cells[i].text = r.tables[1].cells[i].text.replacingOccurrences(of: ".", with: i % 2 == 0 ? "," : "/") }
        XCTAssertEqual(short(read(r, "Max")), maxShifts)
    }

    // MARK: Nur Textzeilen (iOS 18 oder kein Raster gefunden)

    let lineShifts = ["2026-12-21 06:00-14:00 ok", "2026-12-23 13:45-21:10 ok", "2026-12-25 12:00-18:00 ok"]

    func testLinesOnly() {
        let r = Fake.lines()
        XCTAssertEqual(sheet(r)?.reading.usedLines, true)
        XCTAssertEqual(short(read(r, "Max Mustermann")), lineShifts)
        XCTAssertEqual(short(read(r, "Erika Beispiel")), ["2026-12-22 06:00-14:00 ok", "2026-12-26 08:00-13:00 ok"])
    }

    func testLinesUnclearRowTakesNothing() {
        var r = Fake.lines()
        let y = r.lines.first { $0.text.hasPrefix("Mustermann") }!.box.y
        r.lines[r.lines.firstIndex { $0.text.hasPrefix("Fremd") }!].box.y = y + 0.01
        XCTAssertEqual(read(r, "Max Mustermann")?.shifts ?? [], [])
    }

    func testLinesNeedConsistentHeader() {
        let mutations: [(inout ReaderResult, Int) -> Void] = [
            { r, _ in r.lines.removeAll { l in ["Mo ", "Di ", "Mi ", "Do "].contains { l.text.hasPrefix($0) } } },
            { r, i in r.lines[i].text = "Mi 30.12" },
            { r, i in r.lines[i].box.x += 0.1 },
            { r, i in var l = r.lines[i]; l.box.y = 0.67; r.lines.append(l) },
        ]
        for m in mutations {
            var r = Fake.lines()
            m(&r, r.lines.firstIndex { $0.text == "Mi 23.12" }!)
            XCTAssertEqual(read(r, "Max Mustermann")?.shifts ?? [], [])
        }
    }

    func testPieces() {
        func p(_ s: String) -> [String] { PlanText.pieces(of: s).map { String(s[$0]) } }
        XCTAssertEqual(p("Mo 16.11 Di 17.11  Mi 18.11"), ["Mo 16.11", "Di 17.11", "Mi 18.11"])
        XCTAssertEqual(p("07.50 06:00-14:00 00.00 f"), ["07.50", "06:00-14:00", "00.00", "f"])
        XCTAssertEqual(p("Mustermann, Max 07.50 06:00-14:00"), ["Mustermann, Max", "07.50", "06:00-14:00"])
        XCTAssertEqual(p("Gesamt"), ["Gesamt"])
        XCTAssertEqual(p(""), [])
    }
}

extension Result where Failure == GfosPlan.ReadError {
    var failure: GfosPlan.Failure? { if case .failure(let e) = self { return e.failure } else { return nil } }
}

final class PlanPhotoTests: XCTestCase {
    let today = "2026-11-19"

    func testLayoutHidesNameColumn() {
        let l = PlanPhotoLayout.analyze(Fake.plan([Fake.max, Fake.erika]), today: today)!
        XCTAssertEqual(l.weekStart, "2026-11-16")
        XCTAssertEqual(l.shiftCount, 5)
        XCTAssertEqual(l.crop.x, 0)
        XCTAssertEqual(l.crop.y, 0.085, accuracy: 0.001)
        let m = l.masks[0]
        XCTAssertEqual(l.masks.count, 1)
        XCTAssertEqual(m.w * l.crop.w, 0.195, accuracy: 0.005)
        XCTAssertEqual(m.y + m.h, 1, accuracy: 1e-6)
        for n in [0.2, 0.26] { XCTAssertGreaterThanOrEqual((n - l.crop.y) / l.crop.h, m.y) }
        XCTAssertEqual(l.rows.count, 2)
        XCTAssertLessThanOrEqual(l.rows[0].y1, l.rows[1].y0 + 1e-9)
    }

    func testRejects() {
        XCTAssertNil(PlanPhotoLayout.analyze(ReaderResult(tables: [ReaderTable(cells: [Fake.cell("Katze", 0, 0, 0.1, 0.1, 0.2)])], fullText: "Katze"), today: today))
        XCTAssertNil(PlanPhotoLayout.analyze(Fake.plan([Fake.max, Fake.erika], boxes: false), today: today))
        XCTAssertNil(PlanPhotoLayout.analyze(Fake.plan([.init(name: "Mustermann, Max", days: Fake.week(("", "f")))]), today: today))
    }

    func testStrayNamesAndSlantedColumn() {
        var r = Fake.plan([Fake.max, Fake.erika])
        r.tables[0].cells.append(Fake.cell("Verrutscht, Vera", 4, 1, 0.22, 0.32, 0.1))
        XCTAssertEqual(PlanPhotoLayout.analyze(r, today: today)?.masks.count, 2)
        var s = Fake.plan([Fake.max, Fake.erika])
        s.tables[0].cells[s.tables[0].cells.firstIndex { $0.text.contains("Erika") }!].box!.x = 0.055
        let l = PlanPhotoLayout.analyze(s, today: today)!
        XCTAssertGreaterThanOrEqual(l.masks[0].w * l.crop.w, 0.2149)
    }

    /// Auch ohne Raster (iOS 18) müssen alle Namen verdeckt sein.
    func testLinesOnlyAlsoMasked() {
        let r = Fake.lines()
        let l = PlanPhotoLayout.analyze(r, today: today)!
        for n in r.lines where n.text.contains(",") {
            let x1 = (n.box.maxX - l.crop.x) / l.crop.w, y0 = (n.box.y - l.crop.y) / l.crop.h
            XCTAssertTrue(l.masks.contains { $0.x <= n.box.x && $0.maxX >= x1 - 1e-9 && $0.y <= y0 + 1e-9 }, n.text)
        }
    }

    func testSummaryLinesAreNotPeople() {
        var r = Fake.plan([Fake.max, Fake.erika])
        r.tables[0].cells.append(Fake.cell("Personal-Nr.\nStd.", 1, 0, 0.02, 0.14, 0.24))
        r.tables[0].cells.append(Fake.cell("produktive Stunden 15.00", 4, 0, 0.02, 0.35, 0.24))
        let l = PlanPhotoLayout.analyze(r, today: today)!
        XCTAssertEqual(l.rows.count, 2)
        XCTAssertEqual(l.masks[0].w * l.crop.w, 0.195, accuracy: 0.001)
    }
}
