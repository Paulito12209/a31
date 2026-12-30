import Foundation

/// Farbthema der App. Blau ist das Original, alle anderen werden daraus berechnet:
/// gleiche Helligkeit, anderer Farbton. So bleibt die Schrift überall lesbar.
public enum AppTheme: String, CaseIterable, Sendable {
    // Reihenfolge wie in der Auswahl, vier je Zeile
    case gray, blue, red, yellow
    case orange, green, violet, beige

    /// Gilt, solange nichts anderes gewählt ist
    public static let standard = AppTheme.gray

    /// Farbton in Grad und wie kräftig er im Vergleich zum Original ist
    private struct Tone { let hue, strength: Double }

    /// `ink` ersetzt das Dunkelblau, `pastel` das Hellblau.
    private var tones: (ink: Tone, pastel: Tone)? {
        func t(_ hue: Double, _ strength: Double) -> Tone { Tone(hue: hue, strength: strength) }
        switch self {
        case .blue: return nil
        case .violet: return (t(302, 0.95), t(305, 1.2))
        case .red: return (t(15, 0.75), t(16, 1.15))
        case .orange: return (t(42, 0.55), t(58, 1.4))
        case .yellow: return (t(75, 0.4), t(96, 2.1))
        case .green: return (t(160, 0.5), t(152, 1.35))
        case .beige: return (t(60, 0.25), t(78, 0.55))
        case .gray: return (t(285, 0.06), t(265, 0.06))
        }
    }

    /// Rechnet eine Farbe (0xRRGGBB) des Originals um. Was nicht blau ist, etwa Warnfarben, bleibt.
    public func color(_ rgb: UInt32) -> UInt32 {
        guard let tones else { return rgb }
        let lab = Self.lab(rgb)
        let chroma = hypot(lab.a, lab.b)
        var hue = atan2(lab.b, lab.a) * 180 / .pi
        if hue < 0 { hue += 360 }
        guard chroma > 0.002, (200...285).contains(hue) else { return rgb }
        let tone = hue < 255 ? tones.pastel : tones.ink
        let angle = tone.hue * .pi / 180
        // Gelb wirkt bei dieser Helligkeit sonst wie Senf
        let l = self == .yellow && lab.l > 0.7 ? lab.l + 0.3 * (1 - lab.l) : lab.l
        // Gibt es die Farbe auf dem Bildschirm nicht so kräftig, wird sie blasser statt heller oder dunkler
        var c = chroma * tone.strength
        while c > 0.001 {
            if let hit = Self.rgb(l, c * cos(angle), c * sin(angle)) { return hit }
            c *= 0.96
        }
        return Self.rgb(l, 0, 0) ?? rgb
    }

    // MARK: OKLab, ein Farbraum mit gleichmäßiger Helligkeit (Björn Ottosson)

    private static func lab(_ v: UInt32) -> (l: Double, a: Double, b: Double) {
        func linear(_ shift: UInt32) -> Double {
            let x = Double(v >> shift & 0xFF) / 255
            return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
        }
        let r = linear(16), g = linear(8), b = linear(0)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }

    /// `nil`, wenn der Bildschirm die Farbe nicht zeigen kann
    private static func rgb(_ l: Double, _ a: Double, _ b: Double) -> UInt32? {
        let x = pow(l + 0.3963377774 * a + 0.2158037573 * b, 3)
        let y = pow(l - 0.1055613458 * a - 0.0638541728 * b, 3)
        let z = pow(l - 0.0894841775 * a - 1.2914855480 * b, 3)
        var out: UInt32 = 0
        for v in [4.0767416621 * x - 3.3077115913 * y + 0.2309699292 * z,
                  -1.2684380046 * x + 2.6097574011 * y - 0.3413193965 * z,
                  -0.0041960863 * x - 0.7034186147 * y + 1.7076147010 * z] {
            guard (-0.0005...1.0005).contains(v) else { return nil }
            let c = min(1, max(0, v))
            let s = c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055
            out = out << 8 | UInt32((s * 255).rounded())
        }
        return out
    }
}

extension Store {
    public func theme() throws -> AppTheme {
        try meta("theme").flatMap(AppTheme.init(rawValue:)) ?? .standard
    }

    public func setTheme(_ theme: AppTheme) throws {
        try setMeta("theme", theme.rawValue)
    }
}
