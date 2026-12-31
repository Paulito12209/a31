import Foundation

/// Normierte Lage im Bild (0…1), Ursprung oben links.
public struct Box: Equatable {
    public var x: Double
    public var y: Double
    public var w: Double
    public var h: Double
    public init(x: Double, y: Double, w: Double, h: Double) {
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }

    public var midX: Double { x + w / 2 }
    public var midY: Double { y + h / 2 }
    public var maxX: Double { x + w }
    public var maxY: Double { y + h }
}

/// Einzelner erkannter Textschnipsel.
public struct ReaderLine: Equatable {
    public var text: String
    public var box: Box
    public init(text: String, box: Box) {
        self.text = text
        self.box = box
    }
}

public struct ReaderCell: Equatable {
    public var text: String
    public var row: Int
    public var rowSpan: Int
    public var col: Int
    public var colSpan: Int
    public var box: Box?
    public init(text: String, row: Int, rowSpan: Int = 1, col: Int, colSpan: Int = 1, box: Box? = nil) {
        self.text = text
        self.row = row
        self.rowSpan = rowSpan
        self.col = col
        self.colSpan = colSpan
        self.box = box
    }
}

public struct ReaderTable: Equatable {
    public var cells: [ReaderCell]
    public init(cells: [ReaderCell]) { self.cells = cells }
}

/// Was die Texterkennung auf dem iPhone geliefert hat. Enthält echte Namen: bleibt nur im
/// Arbeitsspeicher, wird nie gespeichert, protokolliert oder gesendet.
public struct ReaderResult: Equatable {
    public var tables: [ReaderTable]
    public var lines: [ReaderLine]
    public var fullText: String
    public init(tables: [ReaderTable], lines: [ReaderLine] = [], fullText: String) {
        self.tables = tables
        self.lines = lines
        self.fullText = fullText
    }
}

/// Schmaler Aufsatz auf NSRegularExpression (läuft auf iOS und Linux gleich).
struct Pattern {
    let regex: NSRegularExpression
    init(_ pattern: String, ignoreCase: Bool = false) {
        regex = try! NSRegularExpression(pattern: pattern, options: ignoreCase ? [.caseInsensitive] : [])
    }

    struct Match {
        let range: Range<String.Index>
        /// [0] = ganzer Treffer, dann die Gruppen (leer, wenn nicht getroffen)
        let groups: [String]
    }

    func matches(_ s: String) -> [Match] {
        regex.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { m in
            guard let r = Range(m.range, in: s) else { return nil }
            return Match(range: r, groups: (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } ?? "" })
        }
    }

    func first(_ s: String) -> Match? { matches(s).first }
    func test(_ s: String) -> Bool { regex.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }
    func removing(from s: String) -> String {
        regex.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: " ")
    }
}

enum PlanPattern {
    static let day = Pattern(#"\b(Mo|Di|Mi|Do|Fr|Sa|So)\.?\s*(\d{1,2})\s*[.,/]\s*(\d{1,2})\b"#, ignoreCase: true)
    static let period = Pattern(#"(\d{1,2}\.\d{1,2}\.\d{4})\s*(?:-|–|—|bis)\s*(\d{1,2}\.\d{1,2}\.\d{4})"#, ignoreCase: true)
    static let time = Pattern(#"(\d{1,2})\s*[:.;]\s*(\d{2})\s*[-–—~]\s*(\d{1,2})\s*[:.;]\s*(\d{2})"#)
    static let hours = Pattern(#"(\d{1,2})[.,](\d{2})"#)
    static let onlyHours = Pattern(#"^\s*\d{1,2}[.,]\d{2}\s*$"#)
    static let codeOnly = Pattern(#"^\p{L}{1,5}$"#)
    static let label = Pattern(#"^\s*(?:Personal[-\s]*Nr\b|produktive\s+Stunden\b)"#, ignoreCase: true)
    static let extraCode = Pattern(#"(?<![\d.,:])\d{6}(?![\d.,:])"#)
    static let word = Pattern(#"\p{L}{2,}"#)
    static let commaName = Pattern(#"\p{L}{2,}\s*,\s*\p{L}{2,}"#)
    static let anyName = Pattern(#"\p{L}{2,}\s*[,.]\s*\p{L}{2,}"#)
    static let strayWord = Pattern(#"(?:^|\s)\p{L}{2,5}(?:\s|$)"#)
}

public enum PlanText {
    /// Mehrere „Nachname, Vorname“ im Bild: könnte ein Plan sein, auch wenn er sich nicht lesen lässt.
    public static func looksLikeNameList(_ lines: [String]) -> Bool {
        lines.reduce(0) { $0 + PlanPattern.commaName.matches($1).count } >= 3
    }

    /// Zerlegt eine erkannte Zeile in Tage, Uhrzeiten, Stunden und den Rest. Die einfache
    /// Texterkennung (iOS 18) fasst nebeneinander stehende Spalten oft zu einer Zeile zusammen.
    public static func pieces(of line: String) -> [Range<String.Index>] {
        var taken: [Range<String.Index>] = []
        for p in [PlanPattern.time, PlanPattern.day, PlanRepair.time, PlanRepair.day, PlanPattern.hours] {
            for m in p.matches(line) where !taken.contains(where: { $0.overlaps(m.range) }) { taken.append(m.range) }
        }
        guard !taken.isEmpty else { return line.isEmpty ? [] : [line.startIndex..<line.endIndex] }
        taken.sort { $0.lowerBound < $1.lowerBound }
        var out: [Range<String.Index>] = []
        var at = line.startIndex
        func addRest(_ r: Range<String.Index>) {
            var lo = r.lowerBound
            var hi = r.upperBound
            while lo < hi, line[lo].isWhitespace { lo = line.index(after: lo) }
            while hi > lo, line[line.index(before: hi)].isWhitespace { hi = line.index(before: hi) }
            if lo < hi { out.append(lo..<hi) }
        }
        for r in taken {
            if at < r.lowerBound { addRest(at..<r.lowerBound) }
            out.append(r)
            at = r.upperBound
        }
        if at < line.endIndex { addRest(at..<line.endIndex) }
        return out
    }

    /// `16.11.2026`, `16.11.26` oder `2026-11-16`
    public static func normalizeDate(_ raw: String) -> DayKey? {
        let s = raw.trimmingCharacters(in: .whitespaces)
        let dash = s.split(separator: "-").compactMap { Int($0) }
        if dash.count == 3, s.prefix(4).allSatisfy(\.isNumber) { return Dates.validKey(dash[0], dash[1], dash[2]) }
        let dot = s.split(separator: ".").compactMap { Int($0) }
        guard dot.count == 3 else { return nil }
        return Dates.validKey(dot[2] < 100 ? 2000 + dot[2] : dot[2], dot[1], dot[0])
    }

    public static func normalizeTime(_ h: String, _ m: String) -> String? {
        guard let h = Int(h), let m = Int(m), h <= 24, m <= 59, h < 24 || m == 0 else { return nil }
        return "\(Dates.pad(h % 24)):\(Dates.pad(m))"
    }

    public static func normalizeName(_ s: String) -> String {
        let folded = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "de_DE"))
        let clean = folded.lowercased().unicodeScalars.map { u -> Character in
            ("a"..."z").contains(u) || ("0"..."9").contains(u) ? Character(u) : " "
        }
        return String(clean).split(separator: " ").joined(separator: " ")
    }
}

/// Ausgleichsgerade y = a + b·x
struct LineFit {
    let a: Double
    let b: Double
    init?(_ points: [(Double, Double)]) {
        guard points.count >= 2 else { return nil }
        let n = Double(points.count)
        let mx = points.reduce(0) { $0 + $1.0 } / n
        let my = points.reduce(0) { $0 + $1.1 } / n
        let sxx = points.reduce(0) { $0 + ($1.0 - mx) * ($1.0 - mx) }
        let sxy = points.reduce(0) { $0 + ($1.0 - mx) * ($1.1 - my) }
        guard sxx > 0 else { return nil }
        b = sxy / sxx
        a = my - b * mx
    }
}
