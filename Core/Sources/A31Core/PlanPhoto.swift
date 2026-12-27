import Foundation

/// Rechnet aus, wie ein Plan-Foto zugeschnitten und geschwärzt wird, bevor es gespeichert wird.
/// Geschwärzt wird die ganze Namensspalte, damit auch Personalnummern und schlecht gelesene
/// Namen verschwinden. Nach dem Zuschnitt beziehen sich alle Lagen auf das zugeschnittene Bild.
public struct PlanPhotoLayout: Equatable {
    public struct Band: Equatable {
        public var row: Int
        public var y0: Double
        public var y1: Double
    }

    public var weekStart: DayKey
    public var crop: Box
    public var masks: [Box]
    public var rows: [Band]
    public var shiftCount: Int

    /// `nil`, wenn das Foto kein Plan ist oder die Namen nicht sicher verdeckt werden könnten.
    public static func analyze(_ result: ReaderResult, today: DayKey) -> PlanPhotoLayout? {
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
        var crop = Box(x: 0, y: clamp(top - margin), w: clamp(right + margin), h: 0)
        crop.h = clamp(bottom + margin) - crop.y
        guard crop.w > 0, crop.h > 0 else { return nil }
        func cx(_ x: Double) -> Double { clamp(x / crop.w) }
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
        let rows = Dictionary(grouping: body, by: \.cell.row).filter { namedRows.contains($0.key) }.map { row, cells in
            Band(row: row, y0: cy(cells.map(\.box.y).min() ?? 0), y1: cy(cells.map(\.box.maxY).max() ?? 0))
        }.sorted { $0.y0 < $1.y0 }
        return PlanPhotoLayout(weekStart: monday, crop: crop, masks: masks, rows: rows, shiftCount: p.times)
    }
}
