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

    /// Wie oft das Bild um 90° im Uhrzeigersinn gedreht werden muss, damit die Schrift aufrecht steht: 0 bis 3.
    /// `baselines`: Leserichtung jeder Textzeile in Pixeln, y nach unten. Bei Zweifel 0.
    public static func quarterTurns(baselines: [(dx: Double, dy: Double)]) -> Int {
        var length = [0.0, 0.0, 0.0, 0.0]
        for b in baselines {
            // Schrift nach oben braucht eine Drehung, kopfüber zwei, nach unten drei
            let turns = abs(b.dx) >= abs(b.dy) ? (b.dx >= 0 ? 0 : 2) : (b.dy < 0 ? 1 : 3)
            length[turns] += (b.dx * b.dx + b.dy * b.dy).squareRoot()
        }
        guard baselines.count >= 5, let best = length.indices.max(by: { length[$0] < length[$1] }), length[best] > length.reduce(0, +) * 0.6 else { return 0 }
        return best
    }
}
