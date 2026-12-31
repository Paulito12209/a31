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

    func testQualityPrefersOwnRow() throws {
        let good = try XCTUnwrap(sheet(Fake.plan([Fake.max, Fake.erika, Fake.otto])))
        XCTAssertTrue(good.quality(name: "Max Mustermann").found)
        XCTAssertFalse(good.quality(name: "Gibt Esnicht").found)

        let free = Fake.Person(name: "Mustermann, Max", days: Fake.week(Fake.none))
        let empty = try XCTUnwrap(sheet(Fake.plan([free, Fake.erika, Fake.otto])))
        XCTAssertTrue(empty.quality(name: "Max Mustermann").found)
        XCTAssertLessThan(empty.quality(name: "Max Mustermann"), good.quality(name: "Max Mustermann"))

        // Die eigene Zeile zählt mehr als viele fremde
        let without = try XCTUnwrap(sheet(Fake.plan([Fake.erika, Fake.otto, Fake.erika, Fake.otto])))
        XCTAssertLessThan(without.quality(name: "Max Mustermann"), empty.quality(name: "Max Mustermann"))
    }

    func testReadingsStopWhenSureOrTwiceFree() throws {
        let sure = Fake.Person(name: "Mustermann, Max", days: Fake.week(("07.50", "06:00-14:00")))
        var one = GfosPlan.Readings(name: "Max Mustermann")
        XCTAssertFalse(one.isDone)
        one.add(try XCTUnwrap(sheet(Fake.plan([sure, Fake.erika]))))
        XCTAssertTrue(one.isDone)

        // Leere Zeile: frei oder schlecht gelesen, also noch einmal nachsehen
        let free = Fake.Person(name: "Mustermann, Max", days: Fake.week(Fake.none))
        let empty = try XCTUnwrap(sheet(Fake.plan([free, Fake.erika])))
        var two = GfosPlan.Readings(name: "Max Mustermann")
        two.add(empty)
        XCTAssertFalse(two.isDone)
        two.add(empty)
        XCTAssertTrue(two.isDone)
    }

    func testDoubtfulSheetIsReadTwice() throws {
        // Eigene Zeile sieht gut aus, aber überall sonst fehlen Uhrzeiten: Dann kann auch hier etwas fehlen
        let sure = Fake.Person(name: "Mustermann, Max", days: Fake.week(("07.50", "06:00-14:00")))
        let gaps = Fake.Person(name: "Beispiel, Erika", days: Fake.week(("07.50", ""), ("07.50", ""), ("07.50", "06:00-14:00")))
        let poor = try XCTUnwrap(sheet(Fake.plan([sure, gaps])))
        var r = GfosPlan.Readings(name: "Max Mustermann")
        r.add(poor)
        XCTAssertFalse(r.isDone)
        r.add(poor)
        XCTAssertTrue(r.isDone)
    }

    func testReadingsCompleteEachOther() throws {
        func max(_ d: (String, String)...) -> GfosPlan.Sheet? { sheet(Fake.plan([Fake.erika, Fake.Person(name: "Mustermann, Max", days: d + Array(repeating: ("", ""), count: 7 - d.count)), Fake.otto])) }
        func merged(_ list: GfosPlan.Sheet?...) throws -> GfosPlan.Row {
            var r = GfosPlan.Readings(name: "Max Mustermann")
            for s in list { r.add(try XCTUnwrap(s)) }
            guard case .one(let me) = r.sheets[try XCTUnwrap(r.best)].match(name: "Max Mustermann") else { return GfosPlan.Row(shifts: []) }
            return r.shifts(of: me)
        }
        // Montag fehlt in der einen, Dienstag war in der anderen nur halb zu lesen
        let a = max(("", ""), ("07.50", "06:00-14:00"), ("05.75", "12:00-18:00")), b = max(("07.50", "13:00-21:00"), ("07.50", ""))
        XCTAssertEqual(short(try merged(a, b)), ["2026-11-16 13:00-21:00 ok", "2026-11-17 06:00-14:00 ok", "2026-11-18 12:00-18:00 ok"])
        XCTAssertEqual(try merged(a, b).warnings, [], "Dienstag ist inzwischen gelesen")

        // Passt zu den Stunden und schlägt deshalb eine Zeit, die nicht passt
        XCTAssertEqual(short(try merged(max(("07.50", "08:00-14:00")), max(("07.50", "06:00-14:00")))), ["2026-11-16 06:00-14:00 ok"])
        // Zwei in sich stimmige, aber verschiedene Zeiten: nachfragen
        XCTAssertEqual(short(try merged(max(("07.50", "06:00-14:00")), max(("07.50", "13:00-21:00")))), ["2026-11-16 06:00-14:00 unsure"])
    }

    func testMissingColumnIsReported() throws {
        // Samstag und Sonntag sind auf dem Foto zu blass: weder Kopf noch Zeiten
        let whole = Fake.plan([Fake.erika, Fake.max, Fake.otto])
        var cut = whole
        cut.tables[0].cells.removeAll { (11...14).contains($0.col) }
        let row = try XCTUnwrap(read(cut, "Erika Beispiel"))
        XCTAssertEqual(row.warnings, ["Samstag: Spalte nicht gelesen. Bitte im Foto prüfen."], "Sonntag ist ohnehin frei")
        XCTAssertFalse(row.isSettled)

        // Hat eine zweite Lesung die Spalte gesehen, zählt sie: hier mit Schicht, bei Otto ohne
        var r = GfosPlan.Readings(name: "Erika Beispiel")
        r.add(try XCTUnwrap(sheet(cut)))
        XCTAssertFalse(r.isDone)
        r.add(try XCTUnwrap(sheet(whole)))
        for name in ["Erika Beispiel", "Otto Fremd"] {
            guard case .one(let p) = r.sheets[try XCTUnwrap(r.best)].match(name: name) else { return XCTFail(name) }
            XCTAssertEqual(r.shifts(of: p).warnings, [])
            XCTAssertEqual(r.shifts(of: p).shifts, read(whole, name)?.shifts)
        }
    }

    func testLostDotsAndColonsAreRestored() {
        for (raw, want) in [
            ("06 00-14:00", "06:00-14:00"), ("08 00-13-00", "08:00-13:00"), ("0600-1400", "06:00-14:00"), ("06:00:14:00", "06:00-14:00"),
            ("07 50", "07.50"), ("0750", "07.50"), ("07 50 06 00-14 00", "07.50 06:00-14:00"), ("So 10 01", "So 10.01"), ("DI 05 01", "DI 05.01"),
            // Alles andere bleibt, wie es ist
            ("06:00-14:00", "06:00-14:00"), ("Zeitraum 04.01.2027 - 10.01.2027 KW 1", "Zeitraum 04.01.2027 - 10.01.2027 KW 1"),
            ("Zeitraum 04 01 2027 - 10 01 2027", "Zeitraum 04 01 2027 - 10 01 2027"), ("47110 (1)", "47110 (1)"), ("Mustermann, Max\n47110 (1)", "Mustermann, Max\n47110 (1)"),
            ("000042", "000042"), ("31 77-14:00", "31 77-14:00"), ("06:00-1", "06:00-1"), ("f", "f"),
        ] { XCTAssertEqual(PlanRepair.fix(raw), want) }

        // Ein ganzer Plan ohne Punkte und Doppelpunkte liest sich genauso
        func faded(_ r: ReaderResult) -> ReaderResult {
            var r = r
            func fade(_ s: String) -> String { s.contains("Zeitraum") ? s : s.replacingOccurrences(of: ":", with: " ").replacingOccurrences(of: ".", with: " ") }
            for t in r.tables.indices { for c in r.tables[t].cells.indices { r.tables[t].cells[c].text = fade(r.tables[t].cells[c].text) } }
            for l in r.lines.indices { r.lines[l].text = fade(r.lines[l].text) }
            return r
        }
        let grid = Fake.plan([Fake.max, Fake.erika, Fake.otto]), lines = Fake.lines()
        XCTAssertEqual(short(read(faded(grid), "Max Mustermann")), short(read(grid, "Max Mustermann")))
        XCTAssertEqual(short(read(faded(lines), "Max Mustermann")), short(read(lines, "Max Mustermann")))
    }

    func testBlurIsMeasured() throws {
        let w = 480, h = 480
        /// Streifen wie Schrift, Kanten über `soft` Pixel verwischt
        func picture(_ soft: Int) -> [UInt8] {
            let hard = (0..<w).map { ($0 / 12) % 2 == 0 ? 230.0 : 40.0 }
            let line = (0..<w).map { x -> UInt8 in
                let part = hard[Swift.max(0, x - soft)...min(w - 1, x + soft)]
                return UInt8(part.reduce(0, +) / Double(part.count))
            }
            return Array(repeating: line, count: h).flatMap { $0 }
        }
        let sharp = try XCTUnwrap(Sharpness.detail(gray: picture(0), width: w, height: h)), soft = try XCTUnwrap(Sharpness.detail(gray: picture(4), width: w, height: h))
        XCTAssertLessThan(soft, sharp / 2)
        XCTAssertNil(Sharpness.detail(gray: [UInt8](repeating: 200, count: w * h), width: w, height: h), "leeres Bild")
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
        XCTAssertEqual(l.crop.x, 0.005, accuracy: 0.001)
        XCTAssertEqual(l.crop.y, 0.085, accuracy: 0.001)
        let m = l.masks[0]
        XCTAssertEqual(l.masks.count, 1)
        XCTAssertEqual(l.crop.x + m.w * l.crop.w, 0.195, accuracy: 0.005)
        XCTAssertEqual(m.y + m.h, 1, accuracy: 1e-6)
        for n in [0.2, 0.26] { XCTAssertGreaterThanOrEqual((n - l.crop.y) / l.crop.h, m.y) }
        XCTAssertEqual(l.rows.count, 2)
        XCTAssertLessThanOrEqual(l.rows[0].y1, l.rows[1].y0 + 1e-9)
    }

    /// Eigener Name frei, ein Balken darüber und einer darunter. Kein Nachbar darf zu sehen sein.
    func testOwnNameStaysVisible() throws {
        for r in [Fake.plan([Fake.otto, Fake.max, Fake.erika]), Fake.lines([Fake.otto, Fake.max, Fake.erika])] {
            let l = try XCTUnwrap(PlanPhotoLayout.analyze(r, today: today))
            let sheet = try GfosPlan.open(r, today: today).get()
            guard case .one(let me) = sheet.match(name: "Max Mustermann") else { return XCTFail("Zeile fehlt") }
            let masks = l.masks(showing: me.row)
            XCTAssertEqual(masks.count, 2)
            XCTAssertEqual(masks[1].maxY, 1, accuracy: 1e-6)
            let texts = r.lines.isEmpty ? r.tables[0].cells.map { ($0.text, $0.box!) } : r.lines.map { ($0.text, $0.box) }
            for (text, box) in texts where text.contains(",") {
                let y0 = (box.y - l.crop.y) / l.crop.h, y1 = (box.maxY - l.crop.y) / l.crop.h
                if text.contains("Mustermann") {
                    XCTAssertFalse(masks.contains { $0.y < y1 - 1e-9 && $0.maxY > y0 + 1e-9 }, text)
                } else {
                    XCTAssertTrue(masks.contains { $0.y <= y0 + 1e-9 && $0.maxY >= y1 - 1e-9 }, text)
                }
            }
        }
    }

    func testOwnNameFirstLastAndUnknown() throws {
        let l = try XCTUnwrap(PlanPhotoLayout.analyze(Fake.plan([Fake.max, Fake.erika]), today: today))
        XCTAssertEqual(l.masks(showing: nil), l.masks)
        XCTAssertEqual(l.masks(showing: 99), l.masks)
        // Der Name danach bzw. davor bleibt ganz verdeckt
        XCTAssertTrue(l.masks(showing: 2).contains { $0.y <= (0.26 - l.crop.y) / l.crop.h + 1e-9 && $0.maxY > 0.99 })
        XCTAssertTrue(l.masks(showing: 3).contains { $0.y == l.masks[0].y && $0.maxY >= (0.25 - l.crop.y) / l.crop.h - 1e-9 })
    }

    /// Ragt ein Nachbar in die eigene Zelle, bleibt der ganze Balken.
    func testCrowdedNamesKeepFullBar() throws {
        var r = Fake.plan([Fake.otto, Fake.max, Fake.erika])
        let i = try XCTUnwrap(r.tables[0].cells.firstIndex { $0.text.contains("Erika") })
        r.tables[0].cells[i].box!.y = 0.27
        let l = try XCTUnwrap(PlanPhotoLayout.analyze(r, today: today))
        XCTAssertEqual(l.masks(showing: 3), l.masks)
    }

    func testNameListIsNoticed() {
        XCTAssertTrue(PlanText.looksLikeNameList(["Mustermann, Max", "Beispiel, Erika 07.50", "Fremd, Otto"]))
        XCTAssertFalse(PlanText.looksLikeNameList(["Milch, Butter", "Kasse 3", "06:00-14:00"]))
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
        XCTAssertGreaterThanOrEqual(l.crop.x + l.masks[0].w * l.crop.w, 0.2149)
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

    /// Luft um die eigene Zeile, aber nie über Zeiten der Nachbarn, auch bei eng gesetzten Plänen.
    func testMarkerStopsAtNeighbourTimes() throws {
        for squeeze in [1.0, 0.7, 0.56] {
            var r = Fake.plan([Fake.otto, Fake.max, Fake.erika])
            for i in r.tables[0].cells.indices { r.tables[0].cells[i].box!.y *= squeeze }
            let cells = r.tables[0].cells
            let l = try XCTUnwrap(PlanPhotoLayout.analyze(r, today: today))
            let m = try XCTUnwrap(l.marker(row: 3, width: 1800, height: 900))
            let y0 = l.crop.y + m.lowerBound * l.crop.h, y1 = l.crop.y + m.upperBound * l.crop.h
            for c in cells where c.col > 0 && !c.text.isEmpty {
                if c.row < 3 { XCTAssertLessThanOrEqual(c.box!.maxY, y0 + 1e-9, "\(squeeze)") }
                if c.row > 3 { XCTAssertGreaterThanOrEqual(c.box!.y, y1 - 1e-9, "\(squeeze)") }
                if c.row == 3 { XCTAssertTrue(c.box!.y >= y0 - 1e-9 && c.box!.maxY <= y1 + 1e-9, "\(squeeze)") }
            }
        }
        // Tabellenerkennung: Kästchen ohne Lücke, der Text darin ist kleiner. Dann bleibt Platz für die Luft.
        var r = Fake.plan([Fake.otto, Fake.max, Fake.erika])
        for i in r.tables[0].cells.indices where r.tables[0].cells[i].row > 1 {
            let c = r.tables[0].cells[i], y = 0.2 + Double(c.row - 2) * 0.06
            r.tables[0].cells[i].box!.y = y
            r.tables[0].cells[i].box!.h = 0.06
            if c.col > 0, !c.text.isEmpty { r.lines.append(ReaderLine(text: c.text, box: Box(x: c.box!.x, y: y + 0.015, w: c.box!.w, h: 0.03))) }
        }
        let l = try XCTUnwrap(PlanPhotoLayout.analyze(r, today: today))
        let m = try XCTUnwrap(l.marker(row: 3, width: 1800, height: 900))
        XCTAssertEqual((l.crop.y + m.lowerBound * l.crop.h), max(0.245, 0.26 - 3.0 / 362 * 2 * l.crop.h), accuracy: 1e-6)
        XCTAssertEqual((l.crop.y + m.upperBound * l.crop.h), min(0.335, 0.32 + 3.0 / 362 * 2 * l.crop.h), accuracy: 1e-6)
        XCTAssertNil(l.marker(row: 99, width: 1800, height: 900))
    }

    func testSummaryLinesAreNotPeople() {
        var r = Fake.plan([Fake.max, Fake.erika])
        r.tables[0].cells.append(Fake.cell("Personal-Nr.\nStd.", 1, 0, 0.02, 0.14, 0.24))
        r.tables[0].cells.append(Fake.cell("produktive Stunden 15.00", 4, 0, 0.02, 0.35, 0.24))
        let l = PlanPhotoLayout.analyze(r, today: today)!
        XCTAssertEqual(l.rows.count, 2)
        XCTAssertEqual(l.crop.x + l.masks[0].w * l.crop.w, 0.195, accuracy: 0.001)
    }

    func testSkewFromBaselines() {
        func line(_ degrees: Double, _ length: Double = 100) -> (dx: Double, dy: Double) { (cos(degrees * .pi / 180) * length, sin(degrees * .pi / 180) * length) }
        let tilted = Skew.angle(baselines: (0..<10).map { line(4 + Double($0 % 3 - 1) * 0.2) } + [line(-30, 40), line(25, 40)])
        XCTAssertEqual((tilted ?? 0) * 180 / .pi, 4, accuracy: 0.25)
        XCTAssertNil(Skew.angle(baselines: (0..<10).map { _ in line(0.1) }), "schon gerade")
        XCTAssertNil(Skew.angle(baselines: (0..<3).map { _ in line(5) }), "zu wenig Text")
        XCTAssertNil(Skew.angle(baselines: (0..<10).map { line(Double($0 * 9 - 40)) }), "uneinig")
    }

    /// Gezeichnetes Raster, schräg von der Seite gesehen: nach dem Entzerren sind alle Linien waagerecht und senkrecht.
    func testQuarterTurnsFromReadingDirection() {
        func turns(_ dx: Double, _ dy: Double, _ n: Int = 8) -> Int { Skew.quarterTurns(baselines: Array(repeating: (dx: dx, dy: dy), count: n)) }
        XCTAssertEqual(turns(100, 5), 0)
        XCTAssertEqual(turns(4, -100), 1, "Schrift läuft nach oben")
        XCTAssertEqual(turns(-100, 3), 2, "kopfüber")
        XCTAssertEqual(turns(-4, 100), 3, "Schrift läuft nach unten")
        XCTAssertEqual(turns(0, 100, 3), 0, "zu wenig Text")
        XCTAssertEqual(Skew.quarterTurns(baselines: Array(repeating: (dx: 100, dy: 0), count: 5) + Array(repeating: (dx: 0, dy: 100), count: 5)), 0, "uneindeutig")
    }

    func testRectifyFlattensTiltedTable() throws {
        let w = 1000, h = 700
        // Ebene Tabelle -> Foto
        func photo(_ u: Double, _ v: Double) -> (Double, Double) {
            let d = 1 + 0.12 * u + 0.18 * v
            return ((u - 0.08 * v) / d * 500 + 500, (v + 0.09 * u) / d * 500 + 350)
        }
        var gray = [UInt8](repeating: 220, count: w * h)
        func draw(_ a: (Double, Double), _ b: (Double, Double)) {
            for i in 0...3000 {
                let t = Double(i) / 3000
                let (x, y) = photo(a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t)
                for dy in 0...1 { for dx in 0...1 {
                    let px = Int(x) + dx, py = Int(y) + dy
                    if (0..<w).contains(px), (0..<h).contains(py) { gray[py * w + px] = 40 }
                } }
            }
        }
        let rows = (0...10).map { -0.5 + Double($0) * 0.1 }, columns = (0...7).map { -0.7 + Double($0) * 0.2 }
        for v in rows { draw((-0.7, v), (0.7, v)) }
        for u in columns { draw((u, -0.5), (u, 0.5)) }

        let c = try XCTUnwrap(Rectify.corners(gray: gray, width: w, height: h))
        // Abbildung aus den vier Ecken nachrechnen
        let (p0, p1, p2, p3) = (c[0], c[1], c[2], c[3])
        let sx = p0.x - p1.x + p2.x - p3.x, sy = p0.y - p1.y + p2.y - p3.y
        let (ax, ay, bx, by) = (p1.x - p2.x, p1.y - p2.y, p3.x - p2.x, p3.y - p2.y)
        let det = ax * by - bx * ay
        let g = (sx * by - bx * sy) / det, k = (ax * sy - sx * ay) / det
        func flat(_ p: (Double, Double)) -> (x: Double, y: Double) {
            let s = p.0 / Double(w), t = p.1 / Double(h), d = g * s + k * t + 1
            return (((p1.x - p0.x + g * p1.x) * s + (p3.x - p0.x + k * p3.x) * t + p0.x) / d, ((p1.y - p0.y + g * p1.y) * s + (p3.y - p0.y + k * p3.y) * t + p0.y) / d)
        }
        for v in rows { XCTAssertEqual(flat(photo(-0.7, v)).y, flat(photo(0.7, v)).y, accuracy: 4) }
        for u in columns { XCTAssertEqual(flat(photo(u, -0.5)).x, flat(photo(u, 0.5)).x, accuracy: 4) }
    }

    /// Eine Linie, die schräg aus dem unteren Rand läuft (Tischkante, angeschnittener Plan), ließ die App abstürzen.
    func testRectifySurvivesLinesLeavingThePicture() {
        let w = 200, h = 120
        for up in [false, true] {
            var gray = [UInt8](repeating: 230, count: w * h)
            for x in 0..<w {
                let y = up ? 60 - x : x + 40
                for d in 0...1 where (0..<h).contains(y + d) { gray[(y + d) * w + x] = 20 }
            }
            XCTAssertNil(Rectify.corners(gray: gray, width: w, height: h))
        }
    }

    func testRectifyLeavesStraightOrEmptyPicturesAlone() {
        let w = 600, h = 400
        var gray = [UInt8](repeating: 220, count: w * h)
        XCTAssertNil(Rectify.corners(gray: gray, width: w, height: h), "keine Linien")
        for y in stride(from: 40, to: 380, by: 40) { for x in 30..<570 { gray[y * w + x] = 40 } }
        for x in stride(from: 60, to: 560, by: 80) { for y in 30..<370 { gray[y * w + x] = 40 } }
        XCTAssertNil(Rectify.corners(gray: gray, width: w, height: h), "schon gerade")
    }
}
