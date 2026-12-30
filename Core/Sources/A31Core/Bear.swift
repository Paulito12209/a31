import Foundation

/// Fell des Bären, passend zu den acht Farbthemen und in derselben Reihenfolge, Weiß steht für Grau.
/// `sky`, `mint` und `lilac` heißen so, weil sie unter diesem Namen schon gespeichert sind.
public enum BearColor: String, CaseIterable {
    case white, sky, red, yellow
    case orange, mint, lilac, beige

    /// Gilt, solange nichts anderes gewählt ist
    public static let standard = BearColor.white
}

extension Store {
    public func bearColor() throws -> BearColor {
        try meta("bear_color").flatMap(BearColor.init(rawValue:)) ?? .standard
    }

    public func setBearColor(_ color: BearColor) throws {
        try setMeta("bear_color", color.rawValue)
    }

    /// Bär in der App zeigen. An, solange nichts anderes gewählt ist.
    public func showsMascot() throws -> Bool { try meta("mascot") != "0" }

    public func setShowsMascot(_ on: Bool) throws { try setMeta("mascot", on ? nil : "0") }
}

public enum BearSeason {
    case spring, summer, autumn, winter, christmas, newYearsEve, newYear, easter

    /// Tage mit eigenem Festschmuck neben dem Bären: Baum, Silvesteruhr oder Jahreszahl.
    public var isFestive: Bool { self == .christmas || isTurnOfYear }

    /// Silvester und Neujahr
    public var isTurnOfYear: Bool { self == .newYearsEve || self == .newYear }

    /// Die Festtage haben eigenen Schmuck, gehören aber zum Winter.
    public var isWinter: Bool { self == .winter || isFestive }

    public static func on(_ day: DayKey) -> Self {
        let date = Dates.parts(Dates.startOfDay(day))
        switch date.month {
        case 12: return date.day == 31 ? .newYearsEve : .christmas
        case 1 where date.day == 1: return .newYear
        case 3...5:
            let distance = Dates.daysBetween(easterSunday(date.year), day)
            return (-7...1).contains(distance) ? .easter : .spring
        case 6...8: return .summer
        case 9...11: return .autumn
        default: return .winter
        }
    }

    /// Gregorianische Osterformel nach Meeus/Jones/Butcher.
    private static func easterSunday(_ year: Int) -> DayKey {
        let a = year % 19, b = year / 100, c = year % 100
        let f = (b + 8) / 25, g = (b - f + 1) / 3
        let h = (19 * a + b - b / 4 - g + 15) % 30
        let l = (32 + 2 * (b % 4) + 2 * (c / 4) - h - c % 4) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let n = h + l - 7 * m + 114
        return "\(year)-\(Dates.pad(n / 31))-\(Dates.pad(n % 31 + 1))"
    }
}
