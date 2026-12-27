import Foundation

/// Private Zeiterfassung – reine Logik. Es gibt nur vier Ereignis-Arten, alles andere
/// (Status, Stunden, Pausen) wird daraus berechnet.
///
///     Frei   –shift_start→  Arbeit
///     Arbeit –break_start→  Pause –break_end→ Arbeit
///     Arbeit/Pause –shift_end→ Frei (eine laufende Pause endet mit)
public enum TimeEventType: String, CaseIterable, Codable {
    case shiftStart = "shift_start"
    case breakStart = "break_start"
    case breakEnd = "break_end"
    case shiftEnd = "shift_end"

    public var label: String {
        switch self {
        case .shiftStart: return "Schicht begonnen"
        case .breakStart: return "Pause begonnen"
        case .breakEnd: return "Pause beendet"
        case .shiftEnd: return "Feierabend"
        }
    }

    /// Bei gleicher Uhrzeit endet zuerst die Pause, dann die Schicht.
    var order: Int {
        switch self {
        case .breakEnd: return 0
        case .shiftEnd: return 1
        case .shiftStart: return 2
        case .breakStart: return 3
        }
    }
}

public struct TimeEvent: Identifiable, Equatable {
    public var id: String
    public var type: TimeEventType
    public var at: Date
    /// `app`, `widget` oder `manual`
    public var source: String
    public var shiftId: String?
    public var replacesId: String?
    public var deletedAt: Date?

    public init(id: String, type: TimeEventType, at: Date, source: String = "app", shiftId: String? = nil, replacesId: String? = nil, deletedAt: Date? = nil) {
        self.id = id
        self.type = type
        self.at = at
        self.source = source
        self.shiftId = shiftId
        self.replacesId = replacesId
        self.deletedAt = deletedAt
    }

    public var isManual: Bool { source == "manual" || replacesId != nil }
}

public enum TrackingStatus: Equatable { case free, working, onBreak }

public enum TrackingAction: String, Identifiable {
    case startShift, startBreak, endBreak, endShift
    public var id: String { rawValue }
}

public struct WorkSession: Identifiable, Equatable {
    public struct Pause: Equatable {
        public var start: Date
        public var end: Date?
    }

    public var start: Date
    public var end: Date?
    public var breaks: [Pause] = []
    public var eventIds: [String]
    /// mindestens ein Ereignis wurde nachgetragen oder korrigiert
    public var hasManualEvents: Bool

    public var id: String { eventIds.first ?? "" }

    /// Summe der Pausen; eine laufende Pause zählt bis `now`.
    public func breakDuration(_ now: Date) -> TimeInterval {
        let stop = end ?? now
        return breaks.reduce(0) { $0 + max(0, min($1.end ?? now, stop).timeIntervalSince($1.start)) }
    }

    /// Ende − Beginn − Pausen, nie negativ.
    public func workDuration(_ now: Date) -> TimeInterval {
        max(0, (end ?? now).timeIntervalSince(start) - breakDuration(now))
    }
}

public enum TrackingHint: Equatable {
    /// 6 Stunden gearbeitet, aber noch keine 30 Minuten Pause
    case breakReminder(worked: TimeInterval)
    /// seit über 12 Stunden „Arbeit läuft“ – Feierabend vergessen?
    case longRunning(TimeInterval)
}

public struct TrackingState: Equatable {
    public var status: TrackingStatus = .free
    public var since: Date?
    public var breakSince: Date?
    public var sessions: [WorkSession] = []
    public var ignoredEventIds: [String] = []

    public init(events: [TimeEvent] = []) {
        var open: WorkSession?
        for e in Self.effective(events) {
            switch (e.type, status) {
            case (.shiftStart, .free):
                open = WorkSession(start: e.at, end: nil, eventIds: [e.id], hasManualEvents: e.isManual)
                status = .working
            case (.breakStart, .working):
                open?.breaks.append(.init(start: e.at, end: nil))
                open?.take(e)
                status = .onBreak
            case (.breakEnd, .onBreak):
                open?.closeBreak(e.at)
                open?.take(e)
                status = .working
            case (.shiftEnd, .working), (.shiftEnd, .onBreak):
                if status == .onBreak { open?.closeBreak(e.at) }
                open?.end = e.at
                open?.take(e)
                if let done = open { sessions.append(done) }
                open = nil
                status = .free
            default:
                ignoredEventIds.append(e.id)
            }
        }
        if let open {
            since = open.start
            breakSince = status == .onBreak ? open.breaks.last?.start : nil
            sessions.append(open)
        }
    }

    /// Gelöschte und durch eine Korrektur ersetzte Ereignisse fallen weg, Rest nach Zeitpunkt.
    public static func effective(_ events: [TimeEvent]) -> [TimeEvent] {
        let live = events.filter { $0.deletedAt == nil }
        let replaced = Set(live.compactMap(\.replacesId))
        return live.filter { !replaced.contains($0.id) }.sorted {
            if $0.at != $1.at { return $0.at < $1.at }
            if $0.type != $1.type { return $0.type.order < $1.type.order }
            return $0.id < $1.id
        }
    }

    public static func allowed(_ status: TrackingStatus) -> [TrackingAction] {
        switch status {
        case .free: return [.startShift]
        case .working: return [.startBreak, .endShift]
        case .onBreak: return [.endBreak, .endShift]
        }
    }

    /// Ereignisse einer Aktion; `nil`, wenn sie gerade nicht erlaubt ist.
    public static func events(for action: TrackingAction, in status: TrackingStatus) -> [TimeEventType]? {
        guard allowed(status).contains(action) else { return nil }
        switch action {
        case .startShift: return [.shiftStart]
        case .startBreak: return [.breakStart]
        case .endBreak: return [.breakEnd]
        case .endShift: return status == .onBreak ? [.breakEnd, .shiftEnd] : [.shiftEnd]
        }
    }

    public struct Summary: Equatable {
        public var worked: TimeInterval = 0
        public var breaks: TimeInterval = 0
        public var sessions = 0
    }

    /// Summe aller Abschnitte, deren Beginn in `[from, to)` liegt.
    public func summary(from: Date, to: Date, now: Date) -> Summary {
        sessions.filter { $0.start >= from && $0.start < to }.reduce(into: Summary()) {
            $0.worked += $1.workDuration(now)
            $0.breaks += $1.breakDuration(now)
            $0.sessions += 1
        }
    }

    public func hints(_ now: Date) -> [TrackingHint] {
        guard status != .free, let since, let open = sessions.last else { return [] }
        var out: [TrackingHint] = []
        let running = now.timeIntervalSince(since)
        if running >= 12 * Dates.hour { out.append(.longRunning(running)) }
        let worked = open.workDuration(now)
        if status == .working, worked >= 6 * Dates.hour, open.breakDuration(now) < 30 * Dates.minute {
            out.append(.breakReminder(worked: worked))
        }
        return out
    }
}

private extension WorkSession {
    mutating func take(_ e: TimeEvent) {
        eventIds.append(e.id)
        if e.isManual { hasManualEvents = true }
    }

    mutating func closeBreak(_ at: Date) {
        guard !breaks.isEmpty else { return }
        breaks[breaks.count - 1].end = at
    }
}
