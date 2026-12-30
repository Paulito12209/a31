import Foundation

public struct ReminderSetting: Equatable {
    public var enabled = true
    public var leadMinutes = 120
    /// kommt auch bei Fokus/Ruhe durch
    public var asAlarm = false
    public var appLock = false
    /// Wecker vor jeder Schicht, mit eigener Zeit
    public var wakes = false
    public var wakeLeadMinutes = 90
    public init(enabled: Bool = true, leadMinutes: Int = 120, asAlarm: Bool = false, appLock: Bool = false, wakes: Bool = false, wakeLeadMinutes: Int = 90) {
        self.enabled = enabled
        self.leadMinutes = leadMinutes
        self.asAlarm = asAlarm
        self.appLock = appLock
        self.wakes = wakes
        self.wakeLeadMinutes = wakeLeadMinutes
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

/// Abgleich der Wecker ohne iOS-Teile. Die Kennung besteht aus Beginn und Weckzeit:
/// ändert sich eines davon, ist es ein anderer Wecker und der alte fällt weg.
public enum Wakeups {
    public struct Planned: Equatable {
        public var id: UUID
        public var fireAt: Date
        public var title: String
    }

    public struct Plan: Equatable {
        public var cancel: [UUID]
        public var schedule: [Planned]
    }

    public static func id(start: Date, fireAt: Date) -> UUID {
        func bytes(_ d: Date) -> [UInt8] { withUnsafeBytes(of: Int64(d.timeIntervalSince1970.rounded()).bigEndian, Array.init) }
        let b = bytes(start) + bytes(fireAt)
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }

    /// `existing`: gestellte Wecker, die noch nicht klingeln
    public static func plan(shifts: [Shift], existing: [UUID], setting: ReminderSetting, now: Date) -> Plan {
        let horizon = now.addingTimeInterval(Double(Reminders.horizonDays) * 86_400)
        let lead = Double(Reminders.clampLead(setting.wakeLeadMinutes)) * 60
        var wanted: [UUID: Planned] = [:]
        if setting.wakes {
            for s in shifts where !s.isCancelled && s.start <= horizon {
                let fireAt = s.start.addingTimeInterval(-lead)
                guard fireAt > now else { continue }
                let id = id(start: s.start, fireAt: fireAt)
                wanted[id] = Planned(id: id, fireAt: fireAt, title: "Schicht um \(Dates.time(s.start)) Uhr")
            }
        }
        return Plan(cancel: existing.filter { wanted[$0] == nil }, schedule: wanted.values.filter { !existing.contains($0.id) }.sorted { $0.fireAt < $1.fireAt })
    }
}
