import Foundation

/// Rechnet aus, wie ein Plan-Foto zugeschnitten und geschwärzt wird, bevor es gespeichert wird.
/// Geschwärzt wird die ganze Namensspalte, damit auch Personalnummern und schlecht gelesene
/// Namen verschwinden. Nur der eigene Name kann frei bleiben, siehe `masks(showing:)`. Nach dem Zuschnitt beziehen sich alle Lagen auf das zugeschnittene Bild.
public struct PlanPhotoLayout: Equatable {
    public struct Band: Equatable {
        public var row: Int
        public var y0: Double
        public var y1: Double
        /// So weit darf die Markierung reichen, ohne Zeiten der Nachbarzeilen zu verdecken
        public var top: Double
        public var bottom: Double
    }

    public var weekStart: DayKey
    public var crop: Box
    public var masks: [Box]
    public var rows: [Band]
    public var shiftCount: Int
    /// Höhe der Namenszelle je Zeile, soweit sie frei bleiben darf, ohne einen Nachbarn zu zeigen
    var nameGaps: [Int: ClosedRange<Double>]

    /// `nil`, wenn das Foto kein Plan ist oder die Namen nicht sicher verdeckt werden könnten.
    public static func analyze(_ raw: ReaderResult, today: DayKey) -> PlanPhotoLayout? {
        let result = raw.repaired()
        guard let (p, _) = GfosPlan.bestTable(result, today: today), p.times >= 2, p.useBoxes,
              let monday = GfosPlan.weekStart(p.header, result, today: today),
              let fit = LineFit(p.header.map { (Double($0.weekday), $0.pos) }), fit.b > 0
        else { return nil }
        func clamp(_ v: Double) -> Double { min(1, max(0, v)) }

        let margin = 0.015
        let boxed = p.table.cells.compactMap { c in c.box.map { (cell: c, box: $0) } }
        let top = boxed.map(\.box.y).min() ?? 0
        let bottom = boxed.map(\.box.maxY).max() ?? 1
        let right = boxed.map(\.box.maxX).max() ?? 1
        // Links bleibt nur ein schmaler Rand, sonst ist der Tisch neben dem Blatt mit im Bild
        let start = clamp((boxed.map(\.box.x).min() ?? 0) - margin)
        var crop = Box(x: start, y: clamp(top - margin), w: clamp(right + margin) - start, h: 0)
        crop.h = clamp(bottom + margin) - crop.y
        guard crop.w > 0, crop.h > 0 else { return nil }
        func cx(_ x: Double) -> Double { clamp((x - crop.x) / crop.w) }
        func cy(_ y: Double) -> Double { clamp((y - crop.y) / crop.h) }

        let headerEnd = p.header.map(\.rowEnd).max() ?? 0
        let headerBottom = boxed.filter { $0.cell.row <= headerEnd }.map(\.box.maxY).max() ?? 0
        let mondayStart = fit.a - fit.b / 2
        let body = boxed.filter { $0.cell.row > headerEnd }
        let left = body.filter { $0.box.midX < mondayStart && !PlanPattern.label.test($0.cell.text) }
        guard !left.isEmpty, mondayStart > 0 else { return nil }

        // Bei schrägen Fotos reicht die Namensspalte weiter nach rechts oder beginnt höher als das Kopfende
        let maskRight = max(mondayStart, left.map(\.box.maxX).max() ?? 0)
        let maskTop = cy(min(headerBottom, left.map(\.box.y).min() ?? headerBottom))
        var masks = [Box(x: 0, y: maskTop, w: cx(maskRight), h: 1 - maskTop)]
        for c in body where c.box.midX >= mondayStart && PlanPattern.anyName.test(c.cell.text) {
            masks.append(Box(x: cx(c.box.x), y: cy(c.box.y), w: c.box.w / crop.w, h: c.box.h / crop.h))
        }

        let namedRows = Set(left.filter { PlanPattern.word.test($0.cell.text) }.map(\.cell.row))
        // Kästchen stoßen lückenlos aneinander, deshalb zählt für die Nachbarn der Text darin
        let filled = boxed.filter { $0.box.midX >= mondayStart && !$0.cell.text.isEmpty }.map { (row: $0.cell.row, box: $0.box) }
        let texts = result.lines.filter { $0.box.midX >= mondayStart }.compactMap { l in
            filled.first { $0.box.x <= l.box.midX && l.box.midX <= $0.box.maxX && $0.box.y <= l.box.midY && l.box.midY <= $0.box.maxY }.map { (row: $0.row, box: l.box) }
        }
        let times = texts.isEmpty ? filled : texts
        let rows = Dictionary(grouping: body, by: \.cell.row).filter { namedRows.contains($0.key) }.map { row, cells in
            let y0 = cells.map(\.box.y).min() ?? 0, y1 = cells.map(\.box.maxY).max() ?? 0
            let own = times.filter { $0.row == row }
            let above = times.filter { $0.row < row }.map(\.box.maxY).max() ?? 0
            let below = times.filter { $0.row > row }.map(\.box.y).min() ?? 1
            // Die eigenen Zeiten liegen immer ganz in der Markierung
            return Band(row: row, y0: cy(y0), y1: cy(y1), top: cy(min(above, own.map(\.box.y).min() ?? y0)), bottom: cy(max(below, own.map(\.box.maxY).max() ?? y1)))
        }.sorted { $0.y0 < $1.y0 }
        // Lage aller Texte in der Namensspalte, auch der einzeln gelesenen Zeilen
        let leftLines = result.lines.filter { $0.box.midX < mondayStart }.map(\.box)
        var gaps: [Int: ClosedRange<Double>] = [:]
        for row in namedRows {
            let own = left.filter { $0.cell.row == row }
            let y0 = own.map(\.box.y).min() ?? 0, y1 = own.map(\.box.maxY).max() ?? 0
            let mid = (y0 + y1) / 2, air = (y1 - y0) * 0.15
            var lo = y0 - air, hi = y1 + air
            let others = left.filter { $0.cell.row != row }.map(\.box) + leftLines.filter { $0.midY < y0 || $0.midY > y1 }
            for o in others {
                if o.midY < mid { lo = max(lo, o.maxY) } else { hi = min(hi, o.y) }
            }
            // Bleibt kaum etwas vom eigenen Namen übrig, liegen die Zeilen zu eng: dann lieber alles verdecken
            guard hi - lo >= (y1 - y0) * 0.6, cy(lo) < cy(hi) else { continue }
            gaps[row] = cy(lo)...cy(hi)
        }
        return PlanPhotoLayout(weekStart: monday, crop: crop, masks: masks, rows: rows, shiftCount: p.times, nameGaps: gaps)
    }

    /// Schwarze Flächen mit freiem eigenen Namen: ein Balken darüber, einer darunter.
    /// Ohne Zeile oder ohne sicheren Abstand zu den Nachbarn bleibt der Balken ganz.
    public func masks(showing row: Int?) -> [Box] {
        guard let row, let gap = nameGaps[row], let bar = masks.first else { return masks }
        let above = Box(x: bar.x, y: bar.y, w: bar.w, h: gap.lowerBound - bar.y)
        let below = Box(x: bar.x, y: gap.upperBound, w: bar.w, h: bar.maxY - gap.upperBound)
        return [above, below].filter { $0.h > 0 } + masks.dropFirst()
    }

    /// Markierung der eigenen Zeile: ihre erkannte Höhe und dazu in der Liste (rund 362 Punkte breit) je 3 Punkte Luft,
    /// weil das Papier nie ganz glatt ist. Vor den Zeiten darüber und darunter hört sie auf, egal wie eng der Plan ist.
    public func marker(row: Int, width: Int, height: Int) -> ClosedRange<Double>? {
        guard let b = rows.first(where: { $0.row == row }), width > 0, height > 0 else { return nil }
        let air = 3.0 / 362 * Double(width) / Double(height)
        let y0 = max(0, b.y0 - air, b.top), y1 = min(1, b.y1 + air, b.bottom)
        return y0 < y1 ? y0...y1 : nil
    }
}
