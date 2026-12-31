import Foundation

/// Findet die Linien der Tabelle in einem Foto und rechnet daraus aus, wie es entzerrt werden muss, damit Zeilen
/// waagerecht und Spalten senkrecht liegen, auch wenn schräg von der Seite fotografiert wurde.
public enum Rectify {
    public struct Point: Equatable {
        public var x: Double
        public var y: Double
        public init(x: Double, y: Double) {
            self.x = x
            self.y = y
        }
    }

    /// Fast waagerechtes Linienstück: Mitte, Steigung und Länge in Pixeln, y zeigt nach unten.
    /// Für Spalten sind x und y vertauscht.
    struct Segment {
        var x: Double
        var y: Double
        var slope: Double
        var length: Double
    }

    /// Neue Lage der Bildecken (oben links, oben rechts, unten rechts, unten links) in Pixeln, y nach unten.
    /// `nil`, wenn das Bild schon gerade ist oder zu wenige Linien zu sehen sind. `gray`: Helligkeit zeilenweise.
    public static func corners(gray: [UInt8], width w: Int, height h: Int) -> [Point]? {
        guard w > 50, h > 50, gray.count == w * h else { return nil }
        var turned = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h { for x in 0..<w { turned[x * h + y] = gray[y * w + x] } }
        return corners(rows: segments(gray, w, h), columns: segments(turned, h, w), width: Double(w), height: Double(h))
    }

    static func corners(rows: [Segment], columns: [Segment], width: Double, height: Double) -> [Point]? {
        let half = max(width, height) / 2
        guard let r = family(rows, cx: width / 2, cy: height / 2, half: half, atLeast: 5) else { return nil }
        // Ohne brauchbare Spaltenlinien bleibt es beim Drehen
        var c = (tilt: -r.tilt, bend: 0.0)
        if let found = family(columns, cx: height / 2, cy: width / 2, half: half, atLeast: 4), abs(found.tilt + r.tilt) < 0.45 { c = found }

        // Die Spalten dieser Matrix sind die Fluchtpunkte; ihre Umkehrung schiebt beide ins Unendliche.
        // Der Maßstab in der Bildmitte bleibt gleich.
        let a = 1 / (1 + r.tilt * r.tilt).squareRoot(), b = 1 / (1 + c.tilt * c.tilt).squareRoot()
        let m = (a, b * c.tilt, a * r.tilt, b)
        let g = a * r.bend, k = b * c.bend
        let det = m.0 * m.3 - m.1 * m.2
        guard det > 0.3 else { return nil }
        var out: [Point] = []
        var moved = 0.0
        for (px, py) in [(0, 0), (width, 0), (width, height), (0, height)] {
            let x = (px - width / 2) / half, y = (py - height / 2) / half
            let u = (m.3 * x - m.1 * y) / det, v = (m.0 * y - m.2 * x) / det
            let d = 1 - g * u - k * v
            guard d > 0.35 else { return nil }
            out.append(Point(x: u / d * half, y: v / d * half))
            moved = max(moved, abs(u / d - x), abs(v / d - y))
        }
        guard moved > 0.004 else { return nil }
        let left = out.map(\.x).min()!, top = out.map(\.y).min()!
        guard out.map(\.x).max()! - left < width * 2.5, out.map(\.y).max()! - top < height * 2.5 else { return nil }
        return out.map { Point(x: $0.x - left, y: $0.y - top) }
    }

    /// Gemeinsame Flucht vieler Linien: `tilt` ist die Steigung in der Bildmitte, `bend`, wie sie sich übers Bild ändert.
    /// Für eine Linie durch (x, y) gilt: Steigung = tilt + bend · (x · Steigung − y).
    static func family(_ segments: [Segment], cx: Double, cy: Double, half: Double, atLeast: Int) -> (tilt: Double, bend: Double)? {
        let items = segments.sorted { $0.length > $1.length }.prefix(120).map { s in
            (u: ((s.x - cx) * s.slope - (s.y - cy)) / half, s: s.slope, w: s.length)
        }
        guard items.count >= atLeast else { return nil }
        let limit = 0.012
        var best = (tilt: 0.0, bend: 0.0), score = 0.0
        func rate(_ tilt: Double, _ bend: Double) {
            guard abs(bend) < 0.6, abs(tilt) < 0.45 else { return }
            let sum = items.reduce(0) { $0 + max(0, 1 - abs($1.s - tilt - bend * $1.u) / limit) * $1.w }
            if sum > score { (best, score) = ((tilt, bend), sum) }
        }
        for i in items.indices {
            rate(items[i].s, 0)
            for j in items.indices where j > i && abs(items[i].u - items[j].u) > 0.15 {
                let bend = (items[i].s - items[j].s) / (items[i].u - items[j].u)
                rate(items[i].s - bend * items[i].u, bend)
            }
        }
        var fit = best
        var used = 0
        for _ in 0..<3 {
            let near = items.filter { abs($0.s - fit.tilt - fit.bend * $0.u) < limit }
            used = near.count
            let n = near.reduce(0) { $0 + $1.w }
            guard used >= atLeast, n > 0 else { return nil }
            let mu = near.reduce(0) { $0 + $1.w * $1.u } / n, ms = near.reduce(0) { $0 + $1.w * $1.s } / n
            let suu = near.reduce(0) { $0 + $1.w * ($1.u - mu) * ($1.u - mu) }
            // Liegen alle Linien dicht beieinander, lässt sich nur die Drehung bestimmen
            let bend = suu / n > 0.01 ? near.reduce(0) { $0 + $1.w * ($1.u - mu) * ($1.s - ms) } / suu : 0
            guard abs(bend) < 0.6 else { return nil }
            fit = (ms - bend * mu, bend)
        }
        return fit
    }

    /// Verfolgt dunkle, dünne Linien von links nach rechts. Schrift ergibt keine langen, geraden Stücke.
    static func segments(_ g: [UInt8], _ w: Int, _ h: Int) -> [Segment] {
        struct Track {
            var points: [(x: Double, y: Double)]
            var last: Int
            func next(_ x: Int) -> Double {
                let e = points[points.count - 1]
                guard points.count > 12 else { return e.y }
                let s = points[max(0, points.count - 60)]
                return e.y + (e.y - s.y) / max(1, e.x - s.x) * (Double(x) - e.x)
            }
        }
        let reach = 4, contrast = 14, gap = 5
        let shortest = max(50, Double(w) * 0.04)
        var active: [Track] = []
        var out: [Segment] = []
        var ridge = [Bool](repeating: false, count: h)
        var taken = [Bool](repeating: false, count: h)

        func finish(_ t: Track) {
            guard let a = t.points.first, let b = t.points.last, b.x - a.x >= shortest else { return }
            let n = Double(t.points.count)
            let mx = t.points.reduce(0) { $0 + $1.x } / n, my = t.points.reduce(0) { $0 + $1.y } / n
            var sxx = 0.0, sxy = 0.0, syy = 0.0
            for p in t.points {
                sxx += (p.x - mx) * (p.x - mx)
                sxy += (p.x - mx) * (p.y - my)
                syy += (p.y - my) * (p.y - my)
            }
            let slope = sxy / sxx
            guard abs(slope) < 0.5, (max(0, syy - slope * sxy) / n).squareRoot() < 1.2 else { return }
            out.append(Segment(x: mx, y: my, slope: slope, length: b.x - a.x))
        }

        g.withUnsafeBufferPointer { g in
            for x in 0..<w {
                for y in reach..<(h - reach) {
                    let v = Int(g[y * w + x])
                    ridge[y] = Int(g[(y - reach) * w + x]) - v > contrast && Int(g[(y + reach) * w + x]) - v > contrast
                    taken[y] = false
                }
                var keep: [Track] = []
                for var t in active {
                    let want = t.next(x)
                    var hit: Int?
                    // Läuft die Linie aus dem Bild, bleibt der Bereich leer
                    let from = max(reach, Int(want.rounded()) - 2), to = min(h - reach - 1, Int(want.rounded()) + 2)
                    if from <= to {
                        for y in from...to where ridge[y] && !taken[y] {
                            if hit.map({ g[y * w + x] < g[$0 * w + x] }) ?? true { hit = y }
                        }
                    }
                    if let hit {
                        for y in max(0, hit - 2)...min(h - 1, hit + 2) { taken[y] = true }
                        t.points.append((Double(x), Double(hit)))
                        t.last = x
                        keep.append(t)
                    } else if x - t.last <= gap {
                        keep.append(t)
                    } else {
                        finish(t)
                    }
                }
                active = keep
                var y = reach
                while y < h - reach {
                    guard ridge[y], !taken[y] else { y += 1; continue }
                    var low = y
                    while y < h - reach, ridge[y], !taken[y] {
                        if g[y * w + x] < g[low * w + x] { low = y }
                        y += 1
                    }
                    active.append(Track(points: [(Double(x), Double(low))], last: x))
                }
            }
        }
        active.forEach(finish)
        return out
    }
}
