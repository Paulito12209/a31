import Foundation

/// Passt ein eingegebener Name zur Namenszelle im Plan? Reihenfolge egal („Nachname, Vorname“),
/// Personalnummer und Klammern zählen nicht, kleine Lesefehler sind erlaubt.
public enum NameMatch {
    private static let noise = Pattern(#"\d+|\([^)]*\)"#)

    static func tokens(_ s: String) -> [[Character]] {
        PlanText.normalizeName(noise.removing(from: s)).split(separator: " ").filter { $0.count >= 2 }.map(Array.init)
    }

    /// Jeder Teil des Namens braucht einen eigenen Partner in der Zelle. 0 = passt nicht.
    public static func score(_ name: String, _ cell: String) -> Int {
        let want = tokens(name)
        let have = tokens(cell)
        guard !want.isEmpty, !have.isEmpty else { return 0 }
        var used = Set<Int>()
        var total = 0
        for a in want {
            var best = 0
            var at = -1
            for (i, c) in have.enumerated() where !used.contains(i) {
                let s = tokenScore(a, c)
                if s > best {
                    best = s
                    at = i
                }
            }
            if best == 0 { return 0 }
            used.insert(at)
            total += best
        }
        return total
    }

    private static func tokenScore(_ a: [Character], _ c: [Character]) -> Int {
        if a == c { return 3 }
        if a.count >= 4, c == Array(a.dropFirst()) { return 2 } // erster Buchstabe abgeschnitten
        if c.count >= 3, a.starts(with: c) { return 2 } // im Plan gekürzt
        if a.count >= 3, c.starts(with: a) { return 2 } // Eingabe ist kürzer
        if a.count >= 5, distance(a, c) <= 1 { return 1 } // ein Zeichen verlesen
        return 0
    }

    private static func distance(_ a: [Character], _ b: [Character]) -> Int {
        var d = Array(0...b.count)
        for i in 1...a.count {
            var prev = d[0]
            d[0] = i
            for j in stride(from: 1, through: b.count, by: 1) {
                let tmp = d[j]
                d[j] = min(d[j] + 1, d[j - 1] + 1, prev + (a[i - 1] == b[j - 1] ? 0 : 1))
                prev = tmp
            }
        }
        return d[b.count]
    }
}
