import Foundation

/// Misst, wie verwischt die Schrift auf einem Foto ist.
public enum Sharpness {
    /// Anteil feiner an groben Helligkeitswechseln, 0 bis etwa 1; je kleiner, desto verwischter. `nil`, wenn kaum Schrift zu sehen ist.
    /// `gray`: Helligkeit zeilenweise. Nur bei gleicher Bildbreite vergleichbar.
    public static func detail(gray: [UInt8], width w: Int, height h: Int) -> Double? {
        guard w > 128, h > 128, gray.count == w * h else { return nil }
        // Kacheln: Die ruhigsten zeigen nur das Bildrauschen, das sonst wie Schärfe aussieht
        let side = 32, reach = 6
        var tiles: [(fine: Double, coarse: Double)] = []
        gray.withUnsafeBufferPointer { g in
            for top in stride(from: 0, to: h - side, by: side) {
                for left in stride(from: reach, to: w - side - reach, by: side) {
                    var fine = 0, coarse = 0
                    for y in top..<(top + side) {
                        let row = y * w
                        for x in left..<(left + side) {
                            let a = Int(g[row + x + 1]) - Int(g[row + x - 1]), b = Int(g[row + x + reach]) - Int(g[row + x - reach])
                            fine += a * a
                            coarse += b * b
                        }
                    }
                    tiles.append((Double(fine) / Double(side * side), Double(coarse) / Double(side * side)))
                }
            }
        }
        guard tiles.count >= 20 else { return nil }
        let quiet = tiles.sorted { $0.coarse < $1.coarse }.prefix(max(1, tiles.count / 10))
        let noise = quiet.reduce(0) { $0 + $1.fine } / Double(quiet.count)
        let ratios = tiles.filter { $0.coarse > 150 + 4 * noise }.map { max(0, $0.fine - noise) / ($0.coarse - noise) }.sorted()
        return ratios.count >= 12 ? ratios[ratios.count / 2] : nil
    }
}
