import Foundation

extension GfosPlan {
    /// Mehrere Lesungen desselben Fotos. Was eine übersieht, ergänzt eine andere.
    public struct Readings {
        public private(set) var sheets: [Sheet] = []
        private let name: String
        private var quality: [Quality] = []

        /// `name`: der eigene, wie in den Einstellungen
        public init(name: String) { self.name = name }

        public mutating func add(_ sheet: Sheet) {
            sheets.append(sheet)
            quality.append(sheet.quality(name: name))
        }

        /// Die beste einzelne Lesung; ihr Bild und ihre Namen werden gezeigt.
        public var best: Int? { quality.indices.max { quality[$0] < quality[$1] || (quality[$0] == quality[$1] && $0 > $1) } }

        /// Die eigene Zeile ist in der besten Lesung eindeutig gefunden.
        public var isFound: Bool { best.map { quality[$0].found } ?? false }

        /// Weiteres Lesen lohnt nicht: alles sicher gelesen oder zweimal frei. Ist das übrige Blatt lückenhaft,
        /// kann auch in der eigenen Zeile unbemerkt etwas fehlen, dann braucht es eine zweite Lesung.
        public var isDone: Bool {
            guard let best, case .one(let me) = sheets[best].match(name: name) else { return false }
            let rows = self.rows(of: me), row = Self.combine(rows)
            return row.isSettled ? rows.count >= 2 || quality[best].isClean : row.shifts.isEmpty && row.notes.isEmpty && rows.count >= 2
        }

        /// Schichten einer Person aus der besten Lesung, ergänzt um die übrigen.
        public func shifts(of person: Person) -> Row { Self.combine(rows(of: person)) }

        private func rows(of person: Person) -> [Row] {
            guard let best else { return [] }
            let main = sheets[best]
            return [main.shifts(of: person)] + sheets.indices.compactMap { i in
                guard i != best, sheets[i].reading.weekStart == main.reading.weekStart, case .one(let same) = sheets[i].match(name: person.name) else { return nil }
                return sheets[i].shifts(of: same)
            }
        }

        /// Je Tag gewinnt die Zeit mit den meisten Stimmen; passt sie zu ihren Stunden, zählt sie dreifach.
        /// Widersprechen sich zwei solche Zeiten, soll der Nutzer vergleichen.
        static func combine(_ rows: [Row]) -> Row {
            guard rows.count > 1 else { return rows.first ?? Row(shifts: []) }
            var out = Row(shifts: [])
            let days = Set(rows.flatMap { $0.shifts.map(\.date) + $0.notes.map(\.day) }).sorted()
            for day in days {
                var options: [(shifts: [FoundShift], votes: Int, sure: Bool)] = []
                for row in rows {
                    let found = row.shifts.filter { $0.date == day }
                    guard !found.isEmpty else { continue }
                    let sure = found.allSatisfy { $0.check == .ok }
                    if let i = options.firstIndex(where: { $0.shifts.map(\.slot) == found.map(\.slot) }) {
                        options[i].votes += sure ? 3 : 1
                        if sure, !options[i].sure { options[i] = (found, options[i].votes, true) }
                    } else {
                        options.append((found, sure ? 3 : 1, sure))
                    }
                }
                // Bei Gleichstand gilt die bessere Lesung, sie steht vorn
                var top: (shifts: [FoundShift], votes: Int, sure: Bool)?
                for o in options where o.votes > top?.votes ?? 0 { top = o }
                if var top {
                    if options.count > 1, !top.sure || options.filter(\.sure).count > 1 {
                        for i in top.shifts.indices { top.shifts[i].check = .unsure }
                    }
                    out.shifts += top.shifts
                }
                let notes = rows.flatMap(\.notes).filter { $0.day == day }
                if top == nil {
                    // Hat eine andere Lesung die Spalte gesehen, gilt deren leeres Feld
                    let unseen = notes.filter { $0.kind == .unseen }
                    if let gap = notes.first(where: { $0.kind == .missing }) ?? (unseen.count == rows.count ? unseen.first : nil) { out.notes.append(gap) }
                }
                if let other = notes.first(where: { $0.kind == .other }) { out.notes.append(other) }
            }
            return out
        }
    }
}
