import Foundation

/// Das Einzige, was das Widget von einer Schicht erfährt: Beginn und Ende. Keine Notiz, kein Name.
public struct ShiftTime: Codable, Equatable {
    public var start: Date
    public var end: Date

    public init(start: Date, end: Date) {
        self.start = start
        self.end = end
    }
}

/// Was das Widget zu einem Zeitpunkt zeigt.
public enum NextShift: Equatable {
    /// Schicht heute oder gerade laufend
    case today(ShiftTime)
    /// Schicht an einem späteren Tag
    case later(ShiftTime)
    case none

    public struct Step: Equatable {
        public var date: Date
        public var state: NextShift
        /// Schichten danach, für die Liste im breiten Widget
        public var following: [ShiftTime] = []
    }

    /// So viele Schichten zeigt die Liste.
    static let listLength = 3

    /// Schichten, die gelten und noch nicht vorbei sind, nach Beginn sortiert.
    public static func upcoming(_ shifts: [Shift], now: Date) -> [ShiftTime] {
        shifts.filter { !$0.isCancelled && $0.end > now }
            .map { ShiftTime(start: $0.start, end: $0.end) }
            .sorted { $0.start < $1.start }
    }

    /// Eine Schicht bleibt bis zu ihrem Ende stehen, danach kommt die nächste.
    public static func state(_ shifts: [ShiftTime], at now: Date) -> NextShift {
        guard let next = shifts.filter({ $0.end > now }).min(by: { $0.start < $1.start }) else { return .none }
        let isToday = next.start <= now || Dates.dayKey(next.start) == Dates.dayKey(now)
        return isToday ? .today(next) : .later(next)
    }

    /// Die Schichten nach der, die groß gezeigt wird.
    static func following(_ shifts: [ShiftTime], at now: Date) -> [ShiftTime] {
        Array(shifts.filter { $0.end > now }.sorted { $0.start < $1.start }.dropFirst().prefix(listLength))
    }

    /// Alle Wechsel der Anzeige ab jetzt: um Mitternacht und am Ende jeder Schicht.
    public static func steps(_ shifts: [ShiftTime], from now: Date, days: Int = 14) -> [Step] {
        let today = Dates.dayKey(now)
        let limit = Dates.startOfDay(Dates.addDays(today, days))
        let midnights = days > 0 ? (1...days).map { Dates.startOfDay(Dates.addDays(today, $0)) } : []
        let ends = shifts.map(\.end).filter { $0 > now && $0 <= limit }
        func step(_ date: Date) -> Step { Step(date: date, state: state(shifts, at: date), following: following(shifts, at: date)) }
        var out = [step(now)]
        for date in Set(midnights + ends).sorted() {
            let next = step(date)
            if next.state != out.last?.state || next.following != out.last?.following { out.append(next) }
        }
        return out
    }
}

/// Countdown in der Dynamic Island: wann er zu welcher Schicht erscheint.
public enum ShiftCountdown {
    /// Zwei Stunden vor Beginn
    public static let lead: TimeInterval = 2 * Dates.hour

    public struct Plan: Equatable {
        public var shift: ShiftTime
        /// `nil`: das Zeitfenster läuft schon, sofort zeigen
        public var showAt: Date?
    }

    /// Die nächsten Schichten, die noch nicht begonnen haben.
    public static func plan(_ shifts: [ShiftTime], now: Date, limit: Int = 5) -> [Plan] {
        shifts.filter { $0.start > now }.sorted { $0.start < $1.start }.prefix(limit).map {
            let show = $0.start.addingTimeInterval(-lead)
            return Plan(shift: $0, showAt: show > now ? show : nil)
        }
    }
}
