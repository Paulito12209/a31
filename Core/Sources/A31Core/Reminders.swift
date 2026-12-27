import Foundation

public struct ReminderSetting: Equatable {
    public var enabled = true
    public var leadMinutes = 120
    /// kommt auch bei Fokus/Ruhe durch
    public var asAlarm = false
    public var appLock = false
    public init(enabled: Bool = true, leadMinutes: Int = 120, asAlarm: Bool = false, appLock: Bool = false) {
        self.enabled = enabled
        self.leadMinutes = leadMinutes
        self.asAlarm = asAlarm
        self.appLock = appLock
    }
}

/// Abgleich der Erinnerungen ohne iOS-Teile. Kennung `shift-<id>-v<version>`:
/// ändert sich eine Schicht, steigt die Version, die alte Erinnerung fällt weg.
public enum Reminders {
    public static let prefix = "shift-"
    public static let horizonDays = 14
    public static let leadRange = 5...720

    public struct Scheduled: Equatable {
        public var id: String
        public var fireAt: Date?
        public var asAlarm: Bool
        public init(id: String, fireAt: Date?, asAlarm: Bool) {
            self.id = id
            self.fireAt = fireAt
            self.asAlarm = asAlarm
        }
    }

    public struct Planned: Equatable {
        public var id: String
        public var fireAt: Date
        public var body: String
        public var asAlarm: Bool
    }

    public struct Plan: Equatable {
        public var cancel: [String]
        public var schedule: [Planned]
    }

    public static func id(_ s: Shift) -> String { "\(prefix)\(s.id)-v\(s.version)" }

    public static func clampLead(_ m: Int) -> Int { min(leadRange.upperBound, max(leadRange.lowerBound, m)) }

    /// „Du hast heute Schicht von 09:00 bis 18:00 Uhr.“ – aus Sicht des Zeitpunkts der Erinnerung.
    public static func body(start: Date, end: Date, fireAt: Date) -> String {
        let startKey = Dates.dayKey(start)
        let fireKey = Dates.dayKey(fireAt)
        let when: String
        if startKey == fireKey {
            when = "heute"
        } else if startKey == Dates.addDays(fireKey, 1) {
            when = "morgen"
        } else {
            let p = Dates.parts(start)
            when = "am \(Dates.weekdayLong[p.weekdayIndex]), \(p.day).\(p.month)."
        }
        return "Du hast \(when) Schicht von \(Dates.time(start)) bis \(Dates.time(end)) Uhr."
    }

    public static func plan(shifts: [Shift], existing: [Scheduled], setting: ReminderSetting, now: Date) -> Plan {
        let horizon = now.addingTimeInterval(Double(horizonDays) * 86_400)
        let lead = Double(clampLead(setting.leadMinutes)) * 60
        var wanted: [String: Planned] = [:]
        if setting.enabled {
            for s in shifts where !s.isCancelled && s.start > now && s.start <= horizon {
                let fireAt = s.start.addingTimeInterval(-lead)
                guard fireAt > now else { continue }
                wanted[id(s)] = Planned(id: id(s), fireAt: fireAt, body: body(start: s.start, end: s.end, fireAt: fireAt), asAlarm: setting.asAlarm)
            }
        }
        var cancel: [String] = []
        var keep = Set<String>()
        for e in existing where e.id.hasPrefix(prefix) {
            if let w = wanted[e.id], let at = e.fireAt, abs(at.timeIntervalSince(w.fireAt)) < 1, e.asAlarm == w.asAlarm, !keep.contains(e.id) {
                keep.insert(e.id)
            } else {
                cancel.append(e.id)
            }
        }
        return Plan(cancel: cancel, schedule: wanted.values.filter { !keep.contains($0.id) }.sorted { $0.fireAt < $1.fireAt })
    }
}
