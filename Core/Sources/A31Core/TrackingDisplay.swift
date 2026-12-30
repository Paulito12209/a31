import Foundation

/// Was Dynamic Island und Sperrbildschirm während der Zeiterfassung zeigen. Nur Zeiten, keine Notizen.
public struct TrackingDisplay: Codable, Hashable {
    public enum Phase: String, Codable { case working, onBreak, done }

    public var phase: Phase
    /// Schichtbeginn, in der Pause deren Beginn
    public var since: Date
    /// Ab hier zählt die Uhr hoch. Bei Arbeit um die Pausen verschoben, damit sie die reine Arbeitszeit zeigt.
    public var countFrom: Date
    /// Wann alle Punkte gefüllt sind
    public var fullAt: Date
    /// Summen, erst zum Feierabend gefüllt
    public var worked: TimeInterval
    public var breaks: TimeInterval

    /// Ohne geplantes Ende füllt sich der Ring in acht Stunden.
    static let usualShift = 8 * Dates.hour
    static let usualBreak = 30 * Dates.minute

    /// Läuft gerade etwas? Sonst `nil`.
    public static func running(_ state: TrackingState, plannedEnd: Date?, now: Date) -> TrackingDisplay? {
        guard state.status != .free, let session = state.sessions.last, session.end == nil else { return nil }
        let breaks = session.breakDuration(now)
        var out = TrackingDisplay(phase: .working, since: session.start, countFrom: session.start.addingTimeInterval(breaks),
                                  fullAt: session.start.addingTimeInterval(usualShift), worked: 0, breaks: 0)
        if let plannedEnd, plannedEnd > session.start { out.fullAt = plannedEnd }
        if state.status == .onBreak, let start = state.breakSince {
            out.phase = .onBreak
            out.since = start
            out.countFrom = start
            out.fullAt = start.addingTimeInterval(usualBreak)
        } else {
            // Erst nach einer Pause wichtig: der Ring braucht immer eine Spanne nach vorn
            out.fullAt = max(out.fullAt, out.countFrom.addingTimeInterval(Dates.minute))
        }
        return out
    }

    /// Zusammenfassung kurz nach dem Feierabend, sonst `nil`.
    public static func finished(_ state: TrackingState, now: Date) -> TrackingDisplay? {
        guard state.status == .free, let session = state.sessions.last, let end = session.end, end <= now, now.timeIntervalSince(end) < 5 * Dates.minute else { return nil }
        return TrackingDisplay(phase: .done, since: session.start, countFrom: session.start, fullAt: end, worked: session.workDuration(now), breaks: session.breakDuration(now))
    }

    /// Knöpfe dazu. Sie öffnen nur die App, gestempelt wird erst nach der Rückfrage.
    public var actions: [TrackingAction] {
        switch phase {
        case .working: TrackingState.allowed(.working)
        case .onBreak: TrackingState.allowed(.onBreak)
        case .done: []
        }
    }
}

public extension TrackingAction {
    /// Adresse, mit der ein Knopf außerhalb der App die Rückfrage öffnet.
    var url: URL { URL(string: "a31://zeiten/\(rawValue)")! }

    init?(url: URL) {
        guard url.scheme == "a31", url.host == "zeiten" else { return nil }
        self.init(rawValue: url.lastPathComponent)
    }
}

public extension TrackingState {
    /// Was die laufende Uhr zeigt: reine Arbeitszeit, in der Pause deren Dauer.
    func runningTime(_ now: Date) -> TimeInterval {
        guard let open = sessions.last, open.end == nil else { return 0 }
        return max(0, status == .onBreak ? now.timeIntervalSince(breakSince ?? now) : open.workDuration(now))
    }

    /// „1:05:09“, ohne laufende Schicht „0:00“
    func clock(_ now: Date) -> String {
        guard status != .free else { return "0:00" }
        let sec = Int(runningTime(now))
        return String(format: "%d:%02d:%02d", sec / 3600, sec / 60 % 60, sec % 60)
    }
}
