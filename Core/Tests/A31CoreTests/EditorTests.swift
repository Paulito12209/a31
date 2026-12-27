import XCTest
@testable import A31Core

final class NoteEditorTests: XCTestCase {
    func testLoadsAndSavesUnchanged() {
        for t in ["", "a", "a\nb\n\nc", "[ ] eins\n[x] zwei", "x\n[ ] y\n---\nz\n\nw", "---", "---\n---", "a\n"] { XCTAssertEqual(NoteEditor(text: t).text, t) }
        XCTAssertEqual(NoteEditor(text: "a\nb\n[ ] c").blocks.count, 3)
    }

    func testEnterSplitsCheckbox() {
        var e = NoteEditor(text: "[x] Milch Brot")
        let c = e.enter(in: e.blocks[0].id, at: 6)
        XCTAssertEqual(e.text, "[x] Milch \n[ ] Brot")
        XCTAssertEqual(c, .init(block: e.blocks[1].id, offset: 0))
        XCTAssertNil(e.enter(in: e.blocks[2].id, at: 0)) // im Text macht das Feld selbst eine neue Zeile
    }

    func testEnterInEmptyCheckboxEndsList() {
        var e = NoteEditor(text: "[ ] a\n[ ] ")
        let c = e.enter(in: e.blocks[1].id, at: 0)
        XCTAssertEqual(e.blocks.map(\.kind), [.check(false), .text])
        XCTAssertEqual(c?.block, e.blocks[1].id)
    }

    func testBackspace() {
        var e = NoteEditor(text: "oben\n[ ] Milch")
        let c = e.backspaceAtStart(of: e.blocks[1].id)
        XCTAssertEqual(e.text, "oben\nMilch\n") // darunter war noch die leere Schreibzeile
        XCTAssertEqual(c, .init(block: e.blocks[0].id, offset: 5))

        e = NoteEditor(text: "a\n---\nb")
        let d = e.backspaceAtStart(of: e.blocks[2].id)
        XCTAssertEqual(e.text, "a\nb")
        XCTAssertEqual(d, .init(block: e.blocks[0].id, offset: 2))

        e = NoteEditor(text: "[ ] Mil\nch\nmehr")
        let f = e.backspaceAtStart(of: e.blocks[1].id)
        XCTAssertEqual(e.text, "[ ] Milch\nmehr")
        XCTAssertEqual(f, .init(block: e.blocks[0].id, offset: 3))
        XCTAssertNil(e.backspaceAtStart(of: NoteEditor(text: "x").blocks[0].id))
    }

    func testInsert() {
        var e = NoteEditor(text: "eins\nzwei\ndrei")
        let c = e.insert(.check(false), at: .init(block: e.blocks[0].id, offset: 7))
        XCTAssertEqual(e.text, "eins\nzwei\n[ ] \ndrei")
        XCTAssertEqual(c?.block, e.blocks[1].id)
        e = NoteEditor(text: "")
        _ = e.insert(.divider, at: .init(block: e.blocks[0].id, offset: 0))
        XCTAssertEqual(e.text, "---")
        XCTAssertEqual(e.blocks.last?.kind, .text)
        e = NoteEditor(text: "a\n")
        _ = e.insert(.check(false), at: .init(block: e.blocks[0].id, offset: 2))
        XCTAssertEqual(e.text, "a\n[ ] ")
        e = NoteEditor(text: "Größe 👍 ok")
        _ = e.insert(.check(false), at: nil)
        XCTAssertEqual(e.text, "Größe 👍 ok\n[ ] ")
    }

    func testToggle() {
        var e = NoteEditor(text: "[ ] a")
        e.toggle(e.blocks[0].id)
        XCTAssertEqual(e.text, "[x] a")
    }
}

final class CoverageTests: XCTestCase {
    let header = ["Mo 21.12", "Di 22,12", "Mi 23/12", "Do 24.12", "Fr 25.12", "Sa 26.12", "So 27.12"]
    let shift = ["07.50", "13:15-21:15"]

    func testRank() {
        let fragment = PlanCoverage([header, shift]), partial = PlanCoverage([Array(header.prefix(4)), shift, shift]), full = PlanCoverage([header, shift, shift, shift])
        XCTAssertFalse(PlanCoverage([header]).usable)
        XCTAssertFalse(PlanCoverage([["Mo 21.12", "Mo 21.12"], shift]).usable)
        XCTAssertTrue(partial.isBetter(than: fragment) && full.isBetter(than: partial))
        XCTAssertTrue(full.isComplete(visibleTimes: 3))
        XCTAssertFalse(full.isComplete(visibleTimes: 12))
        XCTAssertFalse(PlanCoverage([header, shift + shift]).isComplete(visibleTimes: 2))
    }

    func testBoxes() {
        let extent = CGRect(x: 10, y: 20, width: 1000, height: 500)
        XCTAssertNil(PlanCoverage.textBounds([], in: extent))
        XCTAssertNil(PlanCoverage.textBounds([CGRect(x: 0, y: 0, width: 1, height: 1)], in: extent))
        let crop = PlanCoverage.textBounds([CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.1), CGRect(x: 0.6, y: 0.7, width: 0.1, height: 0.1)], in: extent)!
        XCTAssertTrue(crop.contains(CGPoint(x: 110, y: 70)) && crop.contains(CGPoint(x: 710, y: 420)))
        let b = PlanCoverage.originalBox(CGRect(x: 0.2, y: 0.1, width: 0.3, height: 0.4), crop: CGRect(x: 110, y: 70, width: 500, height: 200), extent: extent)
        for (a, c) in [(b.x, 0.2), (b.y, 0.7), (b.w, 0.15), (b.h, 0.16)] { XCTAssertEqual(a, c, accuracy: 1e-9) }
    }

    func testFastDateParserMatchesFoundation() {
        let f = ISO8601DateFormatter()
        for s in ["1999-12-31T23:59:59Z", "2000-02-29T00:00:00Z", "2024-02-29T12:30:01Z", "2026-03-01T00:00:00Z", "2100-01-01T05:06:07Z"] { XCTAssertEqual(Dates.parseISO(s), f.date(from: s)) }
        XCTAssertEqual(Dates.parseISO("2026-11-18T13:00:00+01:00"), Dates.parseISO("2026-11-18T12:00:00Z"))
        XCTAssertNil(Dates.parseISO("2026-13-18T12:00:00Z"))
    }
}
