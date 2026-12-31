import CoreGraphics
import Foundation

/// Bewertet, wie viel vom Plan ein Erkennungsversuch gefunden hat, und rechnet Bildlagen um.
public struct PlanCoverage: Equatable {
    public let days: Int
    public let times: Int
    public let rows: Int

    public init(_ table: [[String]]) {
        var found = Set<String>()
        var count = 0
        var lines = 0
        for row in table {
            let text = row.map(PlanRepair.fix).joined(separator: "|")
            for m in PlanPattern.day.matches(text) { found.insert(m.groups[1].lowercased()) }
            let n = PlanPattern.time.matches(text).count
            if n > 0 { lines += 1 }
            count += n
        }
        days = found.count
        times = count
        rows = lines
    }

    /// Ab fünf Tagen zählen die gefundenen Zeiten mehr.
    public func isBetter(than o: PlanCoverage) -> Bool {
        (min(times, 2), min(days, 5), times, days) > (min(o.times, 2), min(o.days, 5), o.times, o.days)
    }

    public var usable: Bool { days >= 2 && times > 0 }

    public func isComplete(visibleTimes: Int) -> Bool { days >= 5 && rows >= 2 && times >= max(2, visibleTimes * 4 / 5) }

    /// Bereich aller Textzeilen plus 3 % Rand in Pixeln; `nil`, wenn das schon das ganze Bild ist.
    public static func textBounds(_ lines: [CGRect], in extent: CGRect) -> CGRect? {
        let boxes = lines.filter { !$0.isEmpty }
        guard var box = boxes.first else { return nil }
        for b in boxes.dropFirst() { box = box.union(b) }
        box = box.insetBy(dx: -0.03, dy: -0.03)
        let pixels = CGRect(x: extent.minX + box.minX * extent.width, y: extent.minY + box.minY * extent.height, width: box.width * extent.width, height: box.height * extent.height)
            .integral.intersection(extent)
        return pixels.isEmpty || pixels == extent ? nil : pixels
    }

    /// Lage im Ausschnitt (Ursprung unten links) → Lage im ganzen Bild (Ursprung oben links).
    public static func originalBox(_ box: CGRect, crop: CGRect, extent: CGRect) -> Box {
        Box(
            x: (crop.minX - extent.minX + box.minX * crop.width) / extent.width,
            y: (extent.maxY - crop.minY - box.maxY * crop.height) / extent.height,
            w: box.width * crop.width / extent.width,
            h: box.height * crop.height / extent.height
        )
    }
}
