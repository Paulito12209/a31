import Foundation

/// Alles zum Mitnehmen als JSON oder CSV. Bilder sind nicht enthalten.
public struct ExportData: Encodable {
    public struct ShiftRow: Encodable {
        public var id: String
        public var startsAt: String
        public var endsAt: String
        public var note: String?
        public var status: String
        /// `plan` oder `eigen`
        public var origin: String
        public init(id: String, startsAt: String, endsAt: String, note: String?, status: String, origin: String) {
            self.id = id; self.startsAt = startsAt; self.endsAt = endsAt; self.note = note; self.status = status; self.origin = origin
        }
    }

    public struct EventRow: Encodable {
        public var id: String
        public var type: String
        public var occurredAt: String
        public var source: String
        public var shiftId: String?
        public var replacesEventId: String?
        public var deletedAt: String?
        public init(_ e: TimeEvent) {
            id = e.id; type = e.type.rawValue; occurredAt = Dates.iso(e.at); source = e.source
            shiftId = e.shiftId; replacesEventId = e.replacesId; deletedAt = e.deletedAt.map(Dates.iso)
        }
    }

    public struct NoteRow: Encodable {
        public var id: String
        public var imageId: String?
        public var text: String
        public var updatedAt: String
        public init(id: String, imageId: String?, text: String, updatedAt: String) {
            self.id = id; self.imageId = imageId; self.text = text; self.updatedAt = updatedAt
        }
    }

    public struct EntryRow: Encodable {
        public var id: String
        public var title: String
        public var createdAt: String
        public var notes: [NoteRow]
        public init(id: String, title: String, createdAt: String, notes: [NoteRow]) {
            self.id = id; self.title = title; self.createdAt = createdAt; self.notes = notes
        }
    }

    public struct ReminderRow: Encodable {
        public var enabled: Bool
        public var leadMinutes: Int
        public var asAlarm: Bool
    }

    public var hinweis = "Private Notiz · keine offizielle Arbeitszeiterfassung. Bilder bleiben auf dem Gerät und sind nicht enthalten."
    public var exportedAt: String
    public var appName: String
    public var shifts: [ShiftRow]
    public var timeEvents: [EventRow]
    public var logEntries: [EntryRow]
    public var reminder: ReminderRow

    public init(exportedAt: String, appName: String, shifts: [ShiftRow], timeEvents: [EventRow], logEntries: [EntryRow], reminder: ReminderSetting) {
        self.exportedAt = exportedAt
        self.appName = appName
        self.shifts = shifts
        self.timeEvents = timeEvents
        self.logEntries = logEntries
        self.reminder = ReminderRow(enabled: reminder.enabled, leadMinutes: reminder.leadMinutes, asAlarm: reminder.asAlarm)
    }

    public func json() -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return (try? enc.encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    static func cell(_ v: String?) -> String {
        guard let v else { return "" }
        return v.contains(where: { ";\"\n\r".contains($0) || $0 == "\r\n" }) ? "\"" + v.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : v
    }

    private static let eventLabel = ["shift_start": "Arbeitsbeginn", "break_start": "Pause Beginn", "break_end": "Pause Ende", "shift_end": "Arbeitsende"]

    /// Semikolon-CSV für Excel und Numbers, Zeiten in deutscher Zeit.
    public func csv() -> String {
        var lines = ["art;datum;beginn;ende;typ;quelle;status;text;utc;id"]
        func row(_ cells: [String?]) { lines.append(cells.map(Self.cell).joined(separator: ";")) }
        func day(_ iso: String) -> String { Dates.parseISO(iso).map(Dates.dayKey) ?? "" }
        func time(_ iso: String) -> String { Dates.parseISO(iso).map(Dates.time) ?? "" }
        for s in shifts { row(["schicht", day(s.startsAt), time(s.startsAt), time(s.endsAt), "", s.origin, s.status, s.note, s.startsAt, s.id]) }
        for e in timeEvents where e.deletedAt == nil {
            row(["zeit", day(e.occurredAt), time(e.occurredAt), "", Self.eventLabel[e.type] ?? e.type, e.source, e.replacesEventId == nil ? "" : "korrektur", "", e.occurredAt, e.id])
        }
        for entry in logEntries {
            for n in entry.notes where !n.text.isEmpty {
                row(["logbuch", day(entry.createdAt), time(entry.createdAt), "", entry.title, "", n.imageId == nil ? "" : "zu Bild", n.text, entry.createdAt, n.id])
            }
        }
        return lines.joined(separator: "\r\n") + "\r\n"
    }
}
