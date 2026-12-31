import Foundation

/// Liest den Aushang „gfos Wochenausgabe“: links Name (+ Personalnummer), dann sieben Tage mit
/// Kopf „Mo 16.11“ und je „Std.“ und „Zeit“, rechts „Gesamt“.
///
/// Abgefangen werden: leere Phantom-Zeilen, verrutschte oder zusammengelegte Spalten (der Tag kommt
/// aus der Lage unter dem Kopf), Streuzeichen, fehlende Stunden und Fotos ohne erkanntes Raster.
public enum GfosPlan {
    /// ok = Stunden passen zur Zeit · unchecked = keine Stunden gelesen · unsure = bitte prüfen
    public enum Check: Equatable { case ok, unchecked, unsure }

    public struct FoundShift: Equatable {
        public var date: DayKey
        public var slot: Slot
        public var hours: Double?
        public var check: Check

        public init(date: DayKey, slot: Slot, hours: Double?, check: Check) {
            self.date = date
            self.slot = slot
            self.hours = hours
            self.check = check
        }
    }

    /// Zeile einer Person. Der Name wird nur zum Auswählen angezeigt.
    public struct Person: Identifiable, Equatable {
        public var row: Int
        public var name: String
        public var id: Int { row }
    }

    public enum Failure: Equatable {
        case notAPlan
        case noDate
    }

    public struct Reading: Equatable {
        /// Montag der Woche
        public var weekStart: DayKey
        /// alle Personen im Plan, für „Welche Zeile bist du?“
        public var people: [Person]
        public var usedLines: Bool
    }

    public struct Row: Equatable {
        public var shifts: [FoundShift]
        var notes: [Note] = []
        public var warnings: [String] { notes.map(\.text) }
        /// Alle Schichten gelesen und jede passt zu ihren Stunden. Eine leere Zeile zählt nicht: Sie kann frei oder schlecht gelesen sein.
        public var isSettled: Bool { !shifts.isEmpty && notes.isEmpty && shifts.allSatisfy { $0.check == .ok } }
    }

    /// Hinweis zu einem Tag.
    struct Note: Equatable {
        enum Kind {
            /// Dort steht wohl eine Schicht, die nicht zu lesen war
            case missing
            /// Die ganze Spalte war nicht zu sehen
            case unseen
            case other
        }
        var day: DayKey
        var kind: Kind
        var text: String
    }

    public enum Match: Equatable {
        case one(Person)
        case several([Person])
        case none
    }

    // MARK: Öffentliche Schritte

    /// Ein gelesener Plan. Erst `people`/`match`, dann `shifts(of:)`.
    public struct Sheet {
        public let reading: Reading
        let layout: Layout

        /// Findet die eigene Zeile. Bei zwei gleich guten Treffern wird nicht geraten.
        public func match(name: String) -> Match {
            let scored = reading.people.map { ($0, NameMatch.score(name, $0.name)) }.filter { $0.1 > 0 }
            guard let best = scored.map(\.1).max() else { return .none }
            let top = scored.filter { $0.1 == best }.map(\.0)
            return top.count == 1 ? .one(top[0]) : .several(top)
        }

        public func shifts(of person: Person) -> Row { layout.shifts(row: person.row, weekStart: reading.weekStart) }

        /// Wie gut das Blatt gelesen wurde, vor allem die eigene Zeile. Zum Vergleich mehrerer Versuche mit demselben Foto.
        public func quality(name: String) -> Quality {
            var own: Row?
            if case .one(let p) = match(name: name) { own = shifts(of: p) }
            let sure = { (r: Row) in r.shifts.filter { $0.check == .ok }.count }
            let rows = reading.people.map { shifts(of: $0) }
            return Quality(
                found: own != nil,
                own: own.map(sure) ?? 0,
                all: rows.reduce(0) { $0 + sure($1) },
                doubts: rows.reduce(0) { $0 + $1.shifts.count - sure($1) + $1.notes.filter { $0.kind != .other }.count }
            )
        }
    }

    /// Größer heißt besser gelesen.
    public struct Quality: Comparable {
        /// Eigene Zeile eindeutig gefunden
        public let found: Bool
        /// Eigene Schichten, bei denen Zeit und Stunden zusammenpassen
        public let own: Int
        /// Dasselbe über alle Zeilen
        public let all: Int
        /// Stellen auf dem ganzen Blatt, an denen etwas fehlt oder nicht zusammenpasst
        public let doubts: Int
        /// Höchstens jede zwanzigste Stelle ist unklar.
        public var isClean: Bool { doubts * 19 <= all }

        public static func < (a: Quality, b: Quality) -> Bool {
            (a.found ? 1 : 0, a.own, a.all) < (b.found ? 1 : 0, b.own, b.all)
        }
    }

    public static func open(_ raw: ReaderResult, today: DayKey) -> Result<Sheet, ReadError> {
        let result = raw.repaired()
        guard let (picked, recovered) = bestTable(result, today: today) else { return .failure(.init(.notAPlan)) }
        guard let monday = weekStart(picked.header, result, today: today) else { return .failure(.init(.noDate)) }
        guard let layout = Layout(picked, recovered: recovered) else { return .failure(.init(.notAPlan)) }
        let people = layout.named.map { Person(row: $0.row, name: displayName($0.name)) }
        return .success(Sheet(reading: Reading(weekStart: monday, people: people, usedLines: recovered), layout: layout))
    }

    public struct ReadError: Error, Equatable {
        public let failure: Failure
        public init(_ f: Failure) { failure = f }
    }

    /// Dauer minus Pause: 15 min, solange danach höchstens 6 h bleiben, sonst 30 min.
    public static func expectedHours(_ slot: Slot) -> Double {
        func minutes(_ t: String) -> Int {
            let p = t.split(separator: ":").compactMap { Int($0) }
            return p.count == 2 ? p[0] * 60 + p[1] : 0
        }
        let s = minutes(slot.start)
        let e = minutes(slot.end)
        let h = Double(e > s ? e - s : e + 1440 - s) / 60
        return h - (h - 0.25 <= 6 + 1e-9 ? 0.25 : 0.5)
    }

    static func displayName(_ raw: String) -> String {
        let clean = Pattern(#"\d+|[\(\)\[\]]"#).removing(from: raw)
        return clean.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    // MARK: Kopf und Tabelle

    struct HeaderDay {
        var weekday: Int
        var day: Int
        var month: Int
        var pos: Double
        var rowEnd: Int
    }

    struct Picked {
        var table: ReaderTable
        var header: [HeaderDay]
        var useBoxes: Bool
        var times: Int
    }

    /// Tabelle aus der Erkennung; fehlt ein brauchbares Raster, aus den Textzeilen nachgebaut.
    static func bestTable(_ result: ReaderResult, today: DayKey) -> (Picked, Bool)? {
        let grid = pickTable(result.tables)
        if let grid, grid.times >= 2 { return (grid, false) }
        if let lines = tableFromLines(result, today: today) { return (lines, true) }
        return grid.map { ($0, false) }
    }

    static func weekdayIndex(_ s: String) -> Int? { Dates.weekdayShort.firstIndex { $0.lowercased() == s.lowercased() } }

    static func pickTable(_ tables: [ReaderTable]) -> Picked? {
        var candidates: [Picked] = []
        for table in tables {
            struct Raw { var weekday: Int; var day: Int; var month: Int; var cell: ReaderCell; var part: Int; var parts: Int }
            var top: [Int: Raw] = [:]
            for cell in table.cells {
                let found = PlanPattern.day.matches(cell.text)
                for (i, m) in found.enumerated() {
                    guard let wd = weekdayIndex(m.groups[1]) else { continue }
                    // je Wochentag nur die oberste Fundstelle (der Kopf)
                    if let old = top[wd], old.cell.row <= cell.row { continue }
                    top[wd] = Raw(weekday: wd, day: Int(m.groups[2]) ?? 0, month: Int(m.groups[3]) ?? 0, cell: cell, part: i, parts: found.count)
                }
            }
            guard top.count >= 2 else { continue }
            let list = top.values.sorted { $0.weekday < $1.weekday }
            let useBoxes = list.allSatisfy { $0.cell.box != nil }
            let header = list.map { r -> HeaderDay in
                let share = Double(2 * r.part + 1) / Double(2 * r.parts)
                let pos: Double
                if useBoxes, let b = r.cell.box {
                    pos = b.x + b.w * share
                } else {
                    pos = Double(r.cell.col) + Double(r.cell.colSpan - 1) * share
                }
                return HeaderDay(weekday: r.weekday, day: r.day, month: r.month, pos: pos, rowEnd: r.cell.row + r.cell.rowSpan - 1)
            }
            let end = header.map(\.rowEnd).max() ?? 0
            let times = table.cells.filter { $0.row > end }.reduce(0) { $0 + PlanPattern.time.matches($1.text).count }
            candidates.append(Picked(table: table, header: header, useBoxes: useBoxes, times: times))
        }
        // Ein Fragment mit Kopf soll keinen lesbaren Plan verdrängen
        func rank(_ p: Picked) -> [Int] { [min(p.times, 2), min(p.header.count, 5), p.times, p.header.count] }
        return candidates.max { rank($0).lexicographicallyPrecedes(rank($1)) }
    }

    static func weekStart(_ header: [HeaderDay], _ result: ReaderResult, today: DayKey) -> DayKey? {
        let text = ([result.fullText] + result.tables.flatMap { $0.cells.map(\.text) } + result.lines.map(\.text)).joined(separator: "\n")
        let period = PlanPattern.period.first(text)
        let from = period.flatMap { PlanText.normalizeDate($0.groups[1]) }
        let to = period.flatMap { PlanText.normalizeDate($0.groups[2]) }
        let reference = from ?? today
        let year = Dates.split(reference).y
        var votes: [DayKey: Int] = [:]
        for h in header {
            let fits = (year - 1...year + 1).compactMap { Dates.validKey($0, h.month, h.day) }.filter { Dates.weekday($0) == h.weekday }
            var key: DayKey?
            if let from, let to { key = fits.first { $0 >= from && $0 <= to } }
            key = key ?? fits.min { abs(Dates.daysBetween(reference, $0)) < abs(Dates.daysBetween(reference, $1)) }
            if let key { votes[Dates.addDays(key, -h.weekday), default: 0] += 1 }
        }
        if let best = votes.max(by: { ($0.value, $1.key) < ($1.value, $0.key) }) { return best.key }
        return from.flatMap { Dates.weekday($0) == 0 ? $0 : nil }
    }

    /// Nur mit stimmigem Wochenkopf und eindeutig ausgerichteten Zeilen; nichts wird aus Fließtext geraten.
    static func tableFromLines(_ result: ReaderResult, today: DayKey) -> Picked? {
        let lines = result.lines.filter { $0.box.w > 0 && $0.box.h > 0 }
        let labels = lines.filter { PlanPattern.day.matches($0.text).count == 1 }
        func cell(_ l: ReaderLine, _ row: Int, _ col: Int) -> ReaderCell { ReaderCell(text: l.text, row: row, col: col, box: l.box) }
        var cells = labels.enumerated().map { cell($1, 0, $0) }
        guard let head = pickTable([ReaderTable(cells: cells)]), head.header.count >= 4, head.header.count == labels.count,
              let monday = weekStart(head.header, result, today: today),
              let columns = LineFit(head.header.map { (Double($0.weekday), $0.pos) }), columns.b > 0,
              let base = LineFit(labels.map { ($0.box.midX, $0.box.midY) })
        else { return nil }
        func dayOf(_ l: ReaderLine) -> Double { (l.box.midX - columns.a) / columns.b }
        // Höhe relativ zur schrägen Kopfzeile, damit Zeiten rechts nicht zur nächsten Person rutschen
        func height(_ l: ReaderLine) -> Double { l.box.midY - base.a - base.b * l.box.midX }

        for l in labels {
            guard let m = PlanPattern.day.first(l.text), let wd = weekdayIndex(m.groups[1]) else { return nil }
            let date = Dates.split(Dates.addDays(monday, wd))
            if date.m != Int(m.groups[3]) || date.d != Int(m.groups[2]) { return nil }
            if abs(dayOf(l) - Double(wd)) > 0.18 || abs(height(l)) > l.box.h { return nil }
        }
        let names = lines
            .filter { dayOf($0) < -0.5 && dayOf($0) > -2 && height($0) > $0.box.h && PlanPattern.anyName.test($0.text) }
            .sorted { height($0) < height($1) }
        guard names.count >= 2 else { return nil }
        cells += names.enumerated().map { cell($1, $0 + 1, 0) }
        var rowsWithTimes = Set<Int>()
        for l in lines {
            let day = Int(dayOf(l).rounded())
            guard (0...6).contains(day), abs(dayOf(l) - Double(day)) <= 0.45, l.box.w <= columns.b else { continue }
            let isTime = PlanPattern.time.matches(l.text).count == 1
            guard isTime || PlanPattern.onlyHours.test(l.text) || PlanPattern.codeOnly.test(l.text.trimmingCharacters(in: .whitespaces)) else { continue }
            let owners = names.indices.filter { abs(height(l) - height(names[$0])) < 0.8 * min(names[$0].box.h, l.box.h) }
            guard owners.count == 1 else { continue } // zwei mögliche Personen: lieber auslassen
            cells.append(cell(l, owners[0] + 1, 2 * day + (isTime ? 2 : 1)))
            if isTime { rowsWithTimes.insert(owners[0] + 1) }
        }
        return rowsWithTimes.count >= 2 ? pickTable([ReaderTable(cells: cells)]) : nil
    }

    // MARK: Zeilen

    struct Layout {
        struct RowData {
            var row: Int
            var rowEnd: Int
            var name = ""
            var nameBox: Box?
            var cells: [ReaderCell] = []
        }

        let useBoxes: Bool
        let fit: LineFit
        var named: [RowData] = []
        /// Werktage ohne Kopf und ohne eine einzige Uhrzeit: abgeschnitten oder zu blass
        private(set) var unseen: Set<Int> = []

        func dayOf(_ pos: Double) -> Double { (pos - fit.a) / fit.b }
        func position(_ c: ReaderCell) -> Double {
            if useBoxes, let b = c.box { return b.midX }
            return Double(c.col) + Double(c.colSpan - 1) / 2
        }

        /// Die schmale Stundenspalte steht am linken Tagesrand, ihre rechte Kante ist eindeutiger.
        func day(_ c: ReaderCell) -> Double {
            if useBoxes, let b = c.box, b.w < fit.b / 2, PlanPattern.onlyHours.test(c.text) { return dayOf(b.maxX) }
            return dayOf(position(c))
        }

        init?(_ p: Picked, recovered: Bool) {
            guard let fit = LineFit(p.header.map { (Double($0.weekday), $0.pos) }), fit.b > 0 else { return nil }
            self.fit = fit
            useBoxes = p.useBoxes
            let headerEnd = p.header.map(\.rowEnd).max() ?? 0
            var rows: [Int: RowData] = [:]
            for c in p.table.cells where c.row > headerEnd {
                var r = rows[c.row] ?? RowData(row: c.row, rowEnd: c.row)
                if day(c) < -0.5 {
                    if !PlanPattern.label.test(c.text), PlanPattern.word.test(c.text) {
                        r.name = r.name.isEmpty ? c.text : "\(r.name) \(c.text)"
                        r.nameBox = r.nameBox ?? c.box
                        r.rowEnd = max(r.rowEnd, c.row + c.rowSpan - 1)
                    }
                } else {
                    r.cells.append(c)
                }
                rows[c.row] = r
            }
            // „Nachname, Vorname“, die wegen schiefer Lage rechts vom Montag gelandet sind
            for (key, var r) in rows where r.name.isEmpty {
                guard let i = r.cells.firstIndex(where: { PlanPattern.commaName.test($0.text) }) else { continue }
                let c = r.cells.remove(at: i)
                r.name = c.text
                r.nameBox = c.box
                r.rowEnd = max(r.rowEnd, c.row + c.rowSpan - 1)
                rows[key] = r
            }
            named = rows.values.filter { !$0.name.isEmpty }.sorted { $0.row < $1.row }
            // Zeilen ohne Namen gehören zur Person, deren Namenszelle sie überspannt oder auf deren Höhe sie liegen
            for r in rows.values.sorted(by: { $0.row < $1.row }) where r.name.isEmpty && r.cells.contains(where: { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                var owner = named.firstIndex { r.row > $0.row && r.row <= $0.rowEnd }
                if owner == nil, useBoxes {
                    let ys = r.cells.compactMap { $0.box?.midY }.sorted()
                    if !ys.isEmpty {
                        let y = ys[ys.count / 2]
                        owner = named.firstIndex { n in n.nameBox.map { y >= $0.y - 0.004 && y <= $0.maxY + 0.004 } ?? false }
                    }
                }
                if let owner { named[owner].cells += r.cells }
            }
            let timed = named.flatMap(\.cells).filter { PlanPattern.time.test($0.text) }.map { Int(day($0).rounded()) }
            unseen = Set(0...5).subtracting(p.header.map(\.weekday)).subtracting(timed)
        }

        func shifts(row: Int, weekStart: DayKey) -> Row {
            guard let data = named.first(where: { $0.row == row }) else { return Row(shifts: []) }
            var perDay: [Int: [String]] = [:]
            func add(_ day: Int, _ text: String) { if (0...6).contains(day) { perDay[day, default: []].append(text) } }
            for c in data.cells.sorted(by: { position($0) < position($1) }) {
                let times = PlanPattern.time.matches(c.text)
                // Zelle über mehrere Tage: Zeiten der Reihe nach verteilen
                if times.count > 1, useBoxes, let b = c.box {
                    let step = b.w / Double(2 * times.count)
                    let first = Int(dayOf(b.x + step).rounded())
                    let last = Int(dayOf(b.maxX - step).rounded())
                    if last - first + 1 == times.count {
                        for (i, t) in times.enumerated() { add(first + i, t.groups[0]) }
                        continue
                    }
                }
                add(Int(day(c).rounded()), c.text)
            }

            var shifts: [FoundShift] = []
            var notes: [Note] = []
            for day in 0..<7 {
                let text = (perDay[day] ?? []).joined(separator: " ")
                let times = PlanPattern.time.matches(text)
                let name = Dates.weekdayLong[day]
                func note(_ text: String, _ kind: Note.Kind) { notes.append(Note(day: Dates.addDays(weekStart, day), kind: kind, text: "\(name): \(text)")) }
                if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, unseen.contains(day) {
                    note("Spalte nicht gelesen. Bitte im Foto prüfen.", .unseen)
                    continue
                }
                if times.isEmpty {
                    let marker = PlanPattern.codeOnly.test(PlanPattern.hours.removing(from: text).trimmingCharacters(in: .whitespacesAndNewlines))
                    if !marker, let h = PlanPattern.hours.first(text), (Int(h.groups[1]) ?? 0) > 0 {
                        note("Stunden ohne Uhrzeit gelesen. Bitte im Foto prüfen.", .missing)
                    }
                    continue
                }
                let rest = PlanPattern.time.removing(from: text)
                if let code = PlanPattern.extraCode.first(rest)?.groups[0] {
                    note("Unter der Uhrzeit steht „\(code)“ (vielleicht eine andere Filiale).", .other)
                }
                let h = PlanPattern.hours.first(PlanPattern.extraCode.removing(from: rest))
                let hours = h.flatMap { Double("\($0.groups[1]).\($0.groups[2])") }
                for t in times {
                    guard let start = PlanText.normalizeTime(t.groups[1], t.groups[2]), let end = PlanText.normalizeTime(t.groups[3], t.groups[4]), start != end else {
                        note("Uhrzeit nicht lesbar. Bitte selbst eintragen.", .missing)
                        continue
                    }
                    let slot = Slot(start: start, end: end)
                    let range = slot.dates(on: Dates.addDays(weekStart, day))
                    var check = Check.unchecked
                    if times.count > 1 || PlanPattern.strayWord.test(text) || range.end.timeIntervalSince(range.start) > 16 * Dates.hour {
                        check = .unsure
                    } else if let hours {
                        check = abs(hours - expectedHours(slot)) <= 0.02 ? .ok : .unsure
                    }
                    shifts.append(FoundShift(date: Dates.addDays(weekStart, day), slot: slot, hours: times.count > 1 ? nil : hours, check: check))
                }
            }
            return Row(shifts: shifts, notes: notes)
        }
    }
}
