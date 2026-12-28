import Foundation

/// Schätzt aus den Grundlinien der Textzeilen, wie schief ein Plan fotografiert ist.
public enum Skew {
    /// Winkel im Bogenmaß, positiv = nach rechts abfallend (y zeigt nach unten). `nil`, wenn nichts zu drehen ist
    /// oder die Zeilen sich nicht einig sind. `baselines`: Verlauf jeder Textzeile von links nach rechts in Pixeln.
    public static func angle(baselines: [(dx: Double, dy: Double)]) -> Double? {
        let found = baselines.compactMap { b -> (angle: Double, weight: Double)? in
            let length = (b.dx * b.dx + b.dy * b.dy).squareRoot()
            guard b.dx > 0, length > 0, abs(b.dy) <= b.dx else { return nil }
            return (atan2(b.dy, b.dx), length)
        }.sorted { $0.angle < $1.angle }
        guard found.count >= 6 else { return nil }
        // Gewichteter Median: lange Zeilen zählen mehr, Ausreißer gar nicht
        let half = found.reduce(0) { $0 + $1.weight } / 2
        var sum = 0.0
        guard let middle = found.first(where: { sum += $0.weight; return sum >= half })?.angle else { return nil }
        let near = found.filter { abs($0.angle - middle) < 3 * .pi / 180 }.reduce(0) { $0 + $1.weight }
        guard near >= half, abs(middle) >= 0.3 * .pi / 180 else { return nil }
        return middle
    }
}
