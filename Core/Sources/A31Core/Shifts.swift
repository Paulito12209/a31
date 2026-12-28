import Foundation

/// Schichten: der gescannte Plan und darüber die eigenen Einträge der Person.
///
/// - `added`   Schicht an einem Tag ohne Plan
/// - `changed` Plan-Schicht gilt mit anderen Uhrzeiten
/// - `off`     Plan-Schicht entfällt
///
/// Grund `sick`: ohne `sickFrom` ist die ganze Schicht krank, mit `sickFrom` gilt sie bis dahin.
/// „Krank“ löst sich nie still auf, „frei“ schon, wenn der Plan dasselbe sagt.
/// `changed`/`off` merken sich die Plan-Zeiten; weicht der Plan später ab, gibt es einen Hinweis.
public struct PlanShift: Identifiable, Equatable {
    public enum Status: String { case planned, changed, cancelled }
    public var id: String
    public var start: Date
    public var end: Date
    public var note: String?
    public var status = Status.planned
    public var version = 1
}

public struct OwnShift: Identifiable, Equatable {
    public enum Kind: String { case added, changed, off }
    public struct Base: Equatable {
        public var id: String
        public var start: Date?
        public var end: Date?
        public init(id: String, start: Date?, end: Date?) {
            self.id = id
            self.start = start
            self.end = end
        }
    }

    public var id: String
    public var kind: Kind
    public var isSick: Bool
    /// ab hier krank; `nil` = ganze Schicht
    public var sickFrom: Date?
    public var start: Date
    public var end: Date
    public var note: String?
    public var base: Base?
    public var version: Int

    public init(id: String, kind: Kind, start: Date, end: Date, isSick: Bool = false, sickFrom: Date? = nil, note: String? = nil, base: Base? = nil, version: Int = 1) {
        self.id = id
        self.kind = kind
        self.start = start
        self.end = end
        self.isSick = isSick
        self.sickFrom = sickFrom
        self.note = note
        self.base = base
        self.version = version
    }

    /// Dieser Eintrag streicht die Schicht (frei oder krank).
    public var isOff: Bool { kind == .off || (isSick && sickFrom == nil) }

    /// Krank während der Schicht – nur, wenn die Uhrzeit wirklich darin liegt.
    var partialSick: Shift.Sick? {
        guard isSick, kind != .off, let from = sickFrom, from > start, from < end else { return nil }
        return .init(from: from, until: end)
    }
}

/// Schicht, wie sie für die Person gilt.
public struct Shift: Identifiable, Equatable {
    public struct Own: Equatable {
        public var id: String
        public var kind: OwnShift.Kind
        public var isSick: Bool
    }

    public struct Conflict: Equatable {
        public var planShiftId: String
        public var start: Date
        public var end: Date
        public var cancelled: Bool
    }

    public struct Sick: Equatable {
        public var from: Date
        public var until: Date
    }

    public var id: String
    public var start: Date
    /// bei „krank ab“ die Uhrzeit des Gehens
    public var end: Date
    public var note: String?
    public var isCancelled: Bool
    public var version: Int
    public var own: Own?
    /// Plan-Zeiten, die der eigene Eintrag ersetzt
    public var plan: OwnShift.Base?
    public var conflict: Conflict?
    public var sick: Sick?

    public enum Motif: Equatable { case dayOff, morning, daytime, night }

    /// Maßgeblich ist der Schichtbeginn, auch bei Arbeit über Mitternacht.
    public var motif: Motif? {
        guard conflict == nil, own?.isSick != true else { return nil }
        if own?.kind == .off { return .dayOff }
        guard !isCancelled else { return nil }
        switch Dates.parts(start).hour {
        case 5..<12: return .morning
        case 12..<20: return .daytime
        default: return .night
        }
    }

    /// Ende, wie es ohne „krank“ gälte.
    public var fullEnd: Date { sick?.until ?? end }

    init(plan p: PlanShift) {
        id = p.id
        start = p.start
        end = p.end
        note = p.note
        isCancelled = p.status == .cancelled
        version = p.version
    }

    init(own o: OwnShift, plan p: PlanShift?, conflict: Conflict?) {
        let part = o.partialSick
        id = o.id
        start = o.start
        end = part?.from ?? o.end
        note = o.note
        isCancelled = o.isOff
        version = o.version
        own = .init(id: o.id, kind: o.kind, isSick: o.isSick)
        plan = p.map { .init(id: $0.id, start: o.base?.start ?? $0.start, end: o.base?.end ?? $0.end) }
        self.conflict = conflict
        sick = part
    }
}

public enum ShiftMerge {
    public struct Result: Equatable {
        /// nach Beginn sortiert; „frei“ erscheint als gestrichen
        public var shifts: [Shift]
        /// eigene Einträge, die der Plan inzwischen genauso enthält
        public var obsolete: [String]
    }

    public static func merge(plan: [PlanShift], own: [OwnShift]) -> Result {
        let byId = Dictionary(plan.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var hidden = Set<String>()
        var out: [Shift] = []
        var obsolete: [String] = []

        func conflict(_ p: PlanShift) -> Shift.Conflict {
            .init(planShiftId: p.id, start: p.start, end: p.end, cancelled: p.status == .cancelled)
        }

        // Erst Änderungen an bestimmten Plan-Schichten, dann freie Einträge
        for o in own where o.kind != .added {
            guard let p = o.base.flatMap({ byId[$0.id] }) else {
                if o.kind == .changed { out.append(Shift(own: o, plan: nil, conflict: nil)) }
                continue
            }
            let cancelled = p.status == .cancelled
            let moved = cancelled || p.start != o.base?.start || p.end != o.base?.end
            if o.kind == .changed {
                if !o.isSick, !cancelled, p.start == o.start, p.end == o.end {
                    obsolete.append(o.id)
                    continue
                }
            } else if cancelled {
                if !o.isSick {
                    obsolete.append(o.id)
                    continue
                }
                hidden.insert(p.id)
                out.append(Shift(own: o, plan: p, conflict: nil))
                continue
            }
            hidden.insert(p.id)
            out.append(Shift(own: o, plan: p, conflict: moved ? conflict(p) : nil))
        }

        for o in own where o.kind == .added {
            let candidates = plan.filter { $0.status != .cancelled && !hidden.contains($0.id) && $0.start < o.end && o.start < $0.end }
            let same = candidates.first { $0.start == o.start && $0.end == o.end }
            if same != nil, !o.isSick {
                obsolete.append(o.id)
                continue
            }
            if let clash = same ?? candidates.first {
                hidden.insert(clash.id)
                out.append(Shift(own: o, plan: nil, conflict: same == nil ? conflict(clash) : nil))
            } else {
                out.append(Shift(own: o, plan: nil, conflict: nil))
            }
        }

        out += plan.filter { !hidden.contains($0.id) }.map(Shift.init(plan:))
        out.sort { $0.start < $1.start }
        return Result(shifts: out, obsolete: obsolete)
    }

    /// Fehlertext oder `nil`.
    public static func validate(start: Date, end: Date) -> String? {
        let minutes = end.timeIntervalSince(start) / 60
        if minutes <= 0 { return "Das Ende muss nach dem Beginn liegen." }
        if minutes > 16 * 60 { return "Eine Schicht darf höchstens 16 Stunden lang sein." }
        return nil
    }

    public static func validateSick(start: Date, end: Date, from: Date) -> String? {
        if from <= start { return "Krank ab muss nach dem Schichtbeginn liegen." }
        if from >= end { return "Krank ab muss vor dem Schichtende liegen, sonst ist es eine ganze Schicht." }
        return nil
    }
}
