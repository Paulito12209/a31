import Foundation

public enum BearColor: String, CaseIterable {
    case sky, white, mint, lilac
}

extension Store {
    public func bearColor() throws -> BearColor {
        try meta("bear_color").flatMap(BearColor.init(rawValue:)) ?? .sky
    }

    public func setBearColor(_ color: BearColor) throws {
        try setMeta("bear_color", color.rawValue)
    }
}

public enum BearSeason {
    case spring, summer, autumn, winter, christmas, easter

    /// Der Dezember hat einen eigenen Festtagsschmuck, gehört aber zum Winter.
    public var isWinter: Bool { self == .winter || self == .christmas }

    public static func on(_ day: DayKey) -> Self {
        let date = Dates.parts(Dates.startOfDay(day))
        switch date.month {
        case 12: return .christmas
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
