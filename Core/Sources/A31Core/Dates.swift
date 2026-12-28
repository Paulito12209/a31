import Foundation

/// Kalendertag in deutscher Zeit als `YYYY-MM-DD`.
public typealias DayKey = String

/// Datums- und Zeithilfen. Gespeichert wird immer UTC, angezeigt immer Europe/Berlin,
/// unabhängig von der Zeitzone des Geräts.
public enum Dates {
    public static let weekdayShort = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
    public static let weekdayLong = ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"]
    public static let monthLong = [
        "Januar", "Februar", "März", "April", "Mai", "Juni",
        "Juli", "August", "September", "Oktober", "November", "Dezember",
    ]

    public static let minute: TimeInterval = 60
    public static let hour: TimeInterval = 3600

    public static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin") ?? .current
        c.locale = Locale(identifier: "de_DE")
        c.firstWeekday = 2
        return c
    }()

    private static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }()

    public struct Parts: Equatable {
        public let year: Int
        public let month: Int
        public let day: Int
        public let hour: Int
        public let minute: Int
        /// 0 = Montag … 6 = Sonntag
        public let weekdayIndex: Int
    }

    public static func parts(_ date: Date) -> Parts {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .weekday], from: date)
        return Parts(
            year: c.year ?? 0, month: c.month ?? 1, day: c.day ?? 1,
            hour: c.hour ?? 0, minute: c.minute ?? 0, weekdayIndex: ((c.weekday ?? 1) + 5) % 7
        )
    }

    /// Immer zweistellig, z. B. `07`.
    public static func pad(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }

    // MARK: Kalendertage

    public static func dayKey(_ date: Date) -> DayKey {
        let p = parts(date)
        return "\(p.year)-\(pad(p.month))-\(pad(p.day))"
    }

    static func split(_ key: DayKey) -> (y: Int, m: Int, d: Int) {
        let n = key.split(separator: "-").map { Int($0) ?? 1 }
        return n.count == 3 ? (n[0], n[1], n[2]) : (2000, 1, 1)
    }

    private static func utcNoon(_ key: DayKey) -> Date {
        let (y, m, d) = split(key)
        return utc.date(from: DateComponents(year: y, month: m, day: d, hour: 12)) ?? Date(timeIntervalSince1970: 0)
    }

    public static func addDays(_ key: DayKey, _ delta: Int) -> DayKey {
        let c = utc.dateComponents([.year, .month, .day], from: utcNoon(key).addingTimeInterval(Double(delta) * 86_400))
        return "\(c.year ?? 2000)-\(pad(c.month ?? 1))-\(pad(c.day ?? 1))"
    }

    /// Ganze Tage von `a` bis `b`.
    public static func daysBetween(_ a: DayKey, _ b: DayKey) -> Int {
        Int((utcNoon(b).timeIntervalSince(utcNoon(a)) / 86_400).rounded())
    }

    /// 0 = Montag … 6 = Sonntag
    public static func weekday(_ key: DayKey) -> Int {
        (utc.component(.weekday, from: utcNoon(key)) + 5) % 7
    }

    public static func monday(of key: DayKey) -> DayKey { addDays(key, -weekday(key)) }

    /// Montag der Woche, die `weeks` Wochen neben der Woche von `key` liegt (1 = nächste, -1 = vorige).
    public static func monday(of key: DayKey, movedBy weeks: Int) -> DayKey { addDays(monday(of: key), 7 * weeks) }

    /// Die sieben Tage (Mo–So) der Woche, in der `key` liegt.
    public static func week(of key: DayKey) -> [DayKey] {
        let mon = monday(of: key)
        return (0..<7).map { addDays(mon, $0) }
    }

    public static func dayNumber(_ key: DayKey) -> Int { split(key).d }

    /// Prüft einen Kalendertag. `nil`, wenn es ihn nicht gibt (z. B. 31.02.).
    static func validKey(_ y: Int, _ m: Int, _ d: Int) -> DayKey? {
        guard (1...12).contains(m), (1...31).contains(d), y > 1900, y < 3000 else { return nil }
        let key = "\(y)-\(pad(m))-\(pad(d))"
        return addDays(key, 0) == key ? key : nil
    }

    // MARK: Uhrzeiten

    /// Deutsche Uhrzeit (`HH:mm`) an einem Tag → Zeitpunkt.
    public static func date(_ key: DayKey, _ hhmm: String) -> Date {
        let (y, m, d) = split(key)
        let t = hhmm.split(separator: ":").map { Int($0) ?? 0 }
        let c = DateComponents(year: y, month: m, day: d, hour: t.first ?? 0, minute: t.count > 1 ? t[1] : 0)
        return calendar.date(from: c) ?? Date(timeIntervalSince1970: 0)
    }

    public static func startOfDay(_ key: DayKey) -> Date { date(key, "00:00") }

    /// `13:00`
    public static func time(_ date: Date) -> String {
        let p = parts(date)
        return "\(pad(p.hour)):\(pad(p.minute))"
    }

    /// `13:00–21:30`
    public static func timeRange(_ start: Date, _ end: Date) -> String { "\(time(start))–\(time(end))" }

    // MARK: Texte

    /// „18. November“
    public static func dayMonth(_ key: DayKey) -> String {
        let (_, m, d) = split(key)
        return "\(d). \(monthLong[m - 1])"
    }

    /// „18. Nov.“
    public static func dayMonthShort(_ key: DayKey) -> String {
        let (_, m, d) = split(key)
        let name = monthLong[m - 1]
        return "\(d). \(name.count <= 4 ? name : "\(name.prefix(m == 9 ? 4 : 3)).")"
    }

    /// „Heute, 18. November“ / „Gestern, …“ / „Montag, 16. November“
    public static func dayHeading(_ key: DayKey, now: Date = Date()) -> String {
        "\(dayName(key, today: dayKey(now))), \(dayMonth(key))"
    }

    /// „Heute“ / „Gestern“ / „Morgen“ / „Mittwoch“
    public static func dayName(_ key: DayKey, today: DayKey) -> String {
        switch daysBetween(today, key) {
        case 0: return "Heute"
        case -1: return "Gestern"
        case 1: return "Morgen"
        default: return weekdayLong[weekday(key)]
        }
    }

    /// „Do, 31. Dez.“
    public static func weekdayDayMonth(_ key: DayKey) -> String { "\(weekdayShort[weekday(key)]), \(dayMonthShort(key))" }

    /// „Mi 18.11.“
    public static func shortDay(_ key: DayKey) -> String {
        let (_, m, d) = split(key)
        return "\(weekdayShort[weekday(key)]) \(pad(d)).\(pad(m))."
    }

    /// „Mi 18.11. · 14:20“
    public static func shortDateTime(_ date: Date) -> String { "\(shortDay(dayKey(date))) · \(time(date))" }

    /// „18. November 2026“
    public static func longDate(_ date: Date) -> String {
        let p = parts(date)
        return "\(p.day). \(monthLong[p.month - 1]) \(p.year)"
    }

    /// Stunden:Minuten, z. B. `3:28`.
    public static func hm(_ seconds: TimeInterval) -> String {
        let total = Int(abs(seconds) / 60)
        return "\(seconds < 0 ? "−" : "")\(total / 60):\(pad(total % 60))"
    }

    /// `8,0 h`
    public static func hoursDecimal(_ seconds: TimeInterval) -> String {
        String(format: "%.1f", seconds / 3600).replacingOccurrences(of: ".", with: ",") + " h"
    }

    /// `2 h 15`, `45 min`, `3 Tage`
    public static func countdown(_ seconds: TimeInterval) -> String {
        let total = max(0, Int((seconds / 60).rounded()))
        let h = total / 60
        if h == 0 { return "\(total) min" }
        if h >= 24 { return h / 24 == 1 ? "1 Tag" : "\(h / 24) Tage" }
        return "\(h) h \(pad(total % 60))"
    }

    // MARK: Wochen

    /// Kalenderwoche nach ISO 8601.
    public static func isoWeek(_ mondayKey: DayKey) -> Int {
        let thursday = addDays(mondayKey, 3)
        return daysBetween("\(split(thursday).y)-01-01", thursday) / 7 + 1
    }

    /// „KW 48 · 23.–28.11.“ bzw. über den Monatswechsel „30.11.–05.12.“ (Mo–Sa)
    public static func weekLabel(_ mondayKey: DayKey) -> String {
        let a = split(mondayKey)
        let b = split(addDays(mondayKey, 5))
        let range = a.m == b.m ? "\(pad(a.d)).–\(pad(b.d)).\(pad(b.m))." : "\(pad(a.d)).\(pad(a.m)).–\(pad(b.d)).\(pad(b.m))."
        return "KW \(isoWeek(mondayKey)) · \(range)"
    }

    /// „Diese Woche · KW 47“, „In 4 Wochen · KW 51“ …
    public static func weekRelativeLabel(_ n: Int, week kw: Int) -> String {
        let name: String
        switch n {
        case 0: name = "Diese Woche"
        case 1: name = "Nächste Woche"
        case 2: name = "Übernächste Woche"
        case -1: name = "Letzte Woche"
        case -2: name = "Vorletzte Woche"
        default: name = n > 0 ? "In \(n) Wochen" : "Vor \(-n) Wochen"
        }
        return "\(name) · KW \(kw)"
    }

    public static func greeting(_ now: Date) -> String {
        switch parts(now).hour {
        case 22...: return "Gute Nacht"
        case 18...: return "Guten Abend"
        case 11...: return "Guten Tag"
        default: return "Guten Morgen"
        }
    }

    // MARK: ISO-Text in der Datenbank

    /// Immer dieselbe Form (`2026-11-18T12:00:00.000Z`), damit Textvergleiche in SQLite stimmen.
    public static func iso(_ date: Date) -> String {
        let ms = Int64((date.timeIntervalSince1970 * 1000).rounded())
        let whole = Date(timeIntervalSince1970: Double(ms.quotientAndRemainder(dividingBy: 1000).quotient))
        let c = utc.dateComponents([.year, .month, .day, .hour, .minute, .second], from: whole)
        let frac = Int(abs(ms % 1000))
        let millis = frac < 10 ? "00\(frac)" : frac < 100 ? "0\(frac)" : "\(frac)"
        return "\(c.year!)-\(pad(c.month!))-\(pad(c.day!))T\(pad(c.hour!)):\(pad(c.minute!)):\(pad(c.second!)).\(millis)Z"
    }

    /// Eigener Leser für die übliche Form: beim Laden vieler Einträge deutlich schneller als ISO8601DateFormatter.
    public static func parseISO(_ text: String) -> Date? { parseFast(text) ?? parseSlow(text) }

    private static func parseFast(_ text: String) -> Date? {
        let b = Array(text.utf8)
        guard b.count == 20 || b.count == 24, b[4] == 45, b[7] == 45, b[10] == 84, b[13] == 58, b[16] == 58, b.last == 90 else { return nil }
        func number(_ from: Int, _ count: Int) -> Int? {
            var n = 0
            for i in from..<from + count {
                guard (48...57).contains(b[i]) else { return nil }
                n = n * 10 + Int(b[i] - 48)
            }
            return n
        }
        guard let y = number(0, 4), let m = number(5, 2), let d = number(8, 2), let h = number(11, 2), let min = number(14, 2), let s = number(17, 2),
              (1...12).contains(m), (1...31).contains(d), h < 24, min < 60, s < 60 else { return nil }
        var ms = 0
        if b.count == 24 {
            guard b[19] == 46, let f = number(20, 3) else { return nil }
            ms = f
        }
        // Tage seit 1970 im gregorianischen Kalender
        let yy = m <= 2 ? y - 1 : y
        let era = yy / 400
        let yoe = yy - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let days = era * 146_097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719_468
        return Date(timeIntervalSince1970: Double(((days * 24 + h) * 60 + min) * 60 + s) + Double(ms) / 1000)
    }

    private static func parseSlow(_ text: String) -> Date? {
        for options: ISO8601DateFormatter.Options in [[.withInternetDateTime, .withFractionalSeconds], [.withInternetDateTime]] {
            let f = ISO8601DateFormatter()
            f.formatOptions = options
            if let d = f.date(from: text) { return d }
        }
        return nil
    }
}
