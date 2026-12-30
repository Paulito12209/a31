import Foundation

public struct LogImage: Identifiable, Equatable {
    public var id: String
    public var entryId: String
    /// Dateiname in `Documents/log-images`
    public var file: String
    public var width: Int?
    public var height: Int?
}

public struct LogNote: Identifiable, Equatable {
    public var id: String
    public var imageId: String?
    public var text: String
    public var updatedAt: Date
}

public struct LogSummary: Identifiable, Equatable {
    public var id: String
    public var title: String
    public var createdAt: Date
    public var images: [LogImage]
    /// Text ohne Markierungen, für Vorschau und Suche
    public var preview: String
    public var isEmpty: Bool { title.isEmpty && preview.isEmpty && images.isEmpty }
}

public struct LogEntry: Identifiable, Equatable {
    public var id: String
    public var title: String
    public var createdAt: Date
    public var images: [LogImage]
    public var notes: [LogNote]
}

public struct PlanPhoto: Identifiable, Equatable, Hashable {
    public var id: String
    public var weekStart: DayKey
    public var file: String
    public var width: Int
    public var height: Int
    public var createdAt: Date
    /// rechter Rand der geschwärzten Namensspalte (0…1)
    public var maskRight: Double?
    /// Höhe der eigenen Zeile (0…1)
    public var row: ClosedRange<Double>?

    public init(id: String, weekStart: DayKey, file: String, width: Int, height: Int, createdAt: Date, maskRight: Double? = nil, row: ClosedRange<Double>? = nil) {
        self.id = id
        self.weekStart = weekStart
        self.file = file
        self.width = width
        self.height = height
        self.createdAt = createdAt
        self.maskRight = maskRight
        self.row = row
    }

    /// Lage der eigenen Zeile in Punkten, wenn das Foto einen Rahmen mittig ausfüllt und übersteht, was nicht passt.
    /// `nil`, wenn die Zeile unbekannt ist oder ganz außerhalb liegt.
    public func rowInFrame(width w: Double, height h: Double) -> ClosedRange<Double>? {
        guard let row, w > 0, h > 0, width > 0, height > 0 else { return nil }
        let full = max(w / Double(width), h / Double(height)) * Double(height)
        let top = (h - full) / 2
        let y0 = max(0, top + row.lowerBound * full), y1 = min(h, top + row.upperBound * full)
        return y0 < y1 ? y0...y1 : nil
    }
}

/// Alle Daten der App in einer lokalen SQLite-Datei. Nichts davon verlässt das iPhone.
public final class Store {
    let db: Database

    public init(path: String) throws {
        db = try Database(path: path)
        try Schema.migrate(db)
    }

    public static func newId() -> String { UUID().uuidString.lowercased() }

    // MARK: Einzelwerte

    public func meta(_ key: String) throws -> String? {
        try db.rows("SELECT value FROM meta WHERE key = ?", [.text(key)]).first?.string("value")
    }

    public func setMeta(_ key: String, _ value: String?) throws {
        if let value {
            try db.run("INSERT INTO meta (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value", [.text(key), .text(value)])
        } else {
            try db.run("DELETE FROM meta WHERE key = ?", [.text(key)])
        }
    }

    /// Name, wie er im Schichtplan steht. Fehlt er, zeigt die App den Start.
    public func planName() throws -> String? { try meta("plan_name") }

    public func setName(_ name: String) throws {
        let full = String(name.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(60))
        try setMeta("plan_name", full)
        try setMeta("display_name", String((full.split(separator: " ").first ?? "").prefix(30)))
    }

    /// Namen unter den Zeichen der Leiste. An, solange nichts anderes gewählt ist.
    public func showsTabNames() throws -> Bool { try meta("tab_names") != "0" }

    public func setShowsTabNames(_ on: Bool) throws { try setMeta("tab_names", on ? nil : "0") }

    /// Zuletzt gewählt: Namen der Kollegen zeigen (Auge bei den Schichtplänen). Anfangs aus.
    public func showsPlanNames() throws -> Bool { try meta("plan_names") == "1" }

    public func setShowsPlanNames(_ on: Bool) throws { try setMeta("plan_names", on ? "1" : nil) }

    // MARK: Übernahme aus der früheren App

    /// Einmalig beim ersten Start der nativen App: Schichten, Zeiten, Logbuch und Fotos bleiben.
    /// Alles, was nur für das frühere Online-Konto da war, wird entfernt.
    /// Gibt `true` zurück, wenn die Übernahme gerade gelaufen ist.
    @discardableResult
    public func adoptPreviousApp() throws -> Bool {
        guard try meta("native_v1") == nil else { return false }
        try db.transaction {
            if try meta("seeded_v1") != nil {
                // Beispieldaten aus „Ohne Konto ausprobieren“, aber nur unveränderte
                try db.run("DELETE FROM shift WHERE employee_code = 'MA-7Q4K'")
                try db.run("""
                    DELETE FROM log_entry WHERE updated_at = created_at
                      AND title IN ('Kassenschulung', 'Übergabe Spätschicht', 'Neue Kühltheke')
                      AND NOT EXISTS (SELECT 1 FROM log_image i WHERE i.entry_id = log_entry.id AND i.storage_key NOT LIKE 'demo:%')
                      AND NOT EXISTS (SELECT 1 FROM log_note n WHERE n.entry_id = log_entry.id AND n.updated_at <> n.created_at)
                    """)
            }
            try db.run("DELETE FROM sync_queue")
            try db.run("DELETE FROM admin_alias")
            try db.run("DELETE FROM own_shift WHERE deleted_at IS NOT NULL")
            try db.run("""
                DELETE FROM meta WHERE key IN ('app_mode', 'demo_chosen', 'seeded_v1', 'account_id', 'employee_code', 'profile',
                  'device_id', 'notes_backup', 'last_sync_at', 'shifts_cursor', 'server_times_cleared_v1', 'server_notes_cleared')
                  OR key LIKE 'own_cursor%'
                """)
            try setMeta("native_v1", Dates.iso(Date()))
        }
        return true
    }

    // MARK: Schichten

    private func plan(_ r: SQLRow) -> PlanShift? {
        guard let id = r.string("id"), let start = r.date("starts_at"), let end = r.date("ends_at") else { return nil }
        return PlanShift(id: id, start: start, end: end, note: r.string("note"), status: r.string("status").flatMap(PlanShift.Status.init) ?? .planned, version: r.int("version") ?? 1)
    }

    private func own(_ r: SQLRow) -> OwnShift? {
        guard let id = r.string("id"), let kind = r.string("kind").flatMap(OwnShift.Kind.init), let start = r.date("starts_at"), let end = r.date("ends_at") else { return nil }
        let sick = r.string("reason") == "sick"
        return OwnShift(
            id: id, kind: kind, start: start, end: end, isSick: sick, sickFrom: sick ? r.date("sick_from") : nil, note: r.string("note"),
            base: r.string("base_shift_id").map { .init(id: $0, start: r.date("base_starts_at"), end: r.date("base_ends_at")) },
            version: r.int("version") ?? 1
        )
    }

    private func planShifts(from: Date, to: Date, including ids: [String]) throws -> [PlanShift] {
        let extra = ids.isEmpty ? "" : " OR id IN (\(ids.map { _ in "?" }.joined(separator: ",")))"
        return try db.rows("SELECT * FROM shift WHERE (ends_at > ? AND starts_at < ?)\(extra) ORDER BY starts_at", [.date(from), .date(to)] + ids.map(SQLValue.text)).compactMap(plan)
    }

    private func merged(from: Date, to: Date) throws -> ShiftMerge.Result {
        let mine = try db.rows("""
            SELECT * FROM own_shift WHERE deleted_at IS NULL
              AND ((ends_at > ? AND starts_at < ?) OR (base_ends_at > ? AND base_starts_at < ?)) ORDER BY starts_at
            """, [.date(from), .date(to), .date(from), .date(to)]).compactMap(own)
        let ids = Array(Set(mine.compactMap { $0.base?.id }))
        return ShiftMerge.merge(plan: try planShifts(from: from, to: to, including: ids), own: mine)
    }

    /// Schichten, wie sie für die Person gelten (Plan + eigene Einträge).
    public func shifts(from: Date, to: Date) throws -> [Shift] {
        try merged(from: from, to: to).shifts.filter { $0.end > from && $0.start < to }
    }

    /// Gescannte Woche übernehmen. Sie ersetzt den bisherigen Plan dieser Woche;
    /// eigene Einträge (frei, krank, geändert) bleiben und werden neu zugeordnet.
    @discardableResult
    public func importWeek(_ monday: DayKey, shifts found: [GfosPlan.FoundShift]) throws -> Int {
        let from = Dates.startOfDay(monday)
        let to = Dates.startOfDay(Dates.addDays(monday, 7))
        var fresh: [PlanShift] = []
        for f in found {
            let d = f.slot.dates(on: f.date)
            guard ShiftMerge.validate(start: d.start, end: d.end) == nil, d.start >= from, d.start < to else { continue }
            let id = "photo:\(Dates.iso(d.start))"
            if !fresh.contains(where: { $0.id == id }) { fresh.append(PlanShift(id: id, start: d.start, end: d.end)) }
        }
        try db.transaction {
            let old = try db.rows("SELECT * FROM shift WHERE starts_at >= ? AND starts_at < ?", [.date(from), .date(to)]).compactMap(plan)
            let versions = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            try db.run("DELETE FROM shift WHERE starts_at >= ? AND starts_at < ?", [.date(from), .date(to)])
            for s in fresh {
                let before = versions[s.id]
                let version = before.map { $0.end == s.end && $0.status != .cancelled ? $0.version : $0.version + 1 } ?? 1
                try db.run("""
                    INSERT INTO shift (id, employee_code, starts_at, ends_at, note, status, version, updated_at)
                    VALUES (?, 'ICH', ?, ?, ?, 'planned', ?, ?)
                    """, [.text(s.id), .date(s.start), .date(s.end), .opt(before?.note), .int(version), .date(Date())])
            }
            // Eigene Änderungen, deren Plan-Schicht ersetzt wurde: an die neue Schicht desselben Tags hängen
            for o in try db.rows("SELECT * FROM own_shift WHERE deleted_at IS NULL AND base_starts_at >= ? AND base_starts_at < ?", [.date(from), .date(to)]).compactMap(own) {
                guard let base = o.base, let start = base.start, !fresh.contains(where: { $0.id == base.id }) else { continue }
                if let twin = fresh.first(where: { Dates.dayKey($0.start) == Dates.dayKey(start) }) {
                    try db.run("UPDATE own_shift SET base_shift_id = ? WHERE id = ?", [.text(twin.id), .text(o.id)])
                }
            }
            for id in try merged(from: from, to: to).obsolete { try removeOwnShift(id) }
        }
        return fresh.count
    }

    /// Anlegen oder ändern. `base` ist die Plan-Schicht, die ersetzt wird (nur beim Anlegen nötig).
    public func saveOwnShift(_ o: OwnShift) throws {
        let note = o.note.map { String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200)) }.flatMap { $0.isEmpty ? nil : $0 }
        let now = SQLValue.date(Date())
        try db.run("""
            INSERT INTO own_shift (id, kind, reason, sick_from, starts_at, ends_at, note, base_shift_id, base_starts_at, base_ends_at,
              version, deleted_at, created_at, updated_at, dirty)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, NULL, ?, ?, 0)
            ON CONFLICT(id) DO UPDATE SET kind = excluded.kind, reason = excluded.reason, sick_from = excluded.sick_from,
              starts_at = excluded.starts_at, ends_at = excluded.ends_at, note = excluded.note, version = own_shift.version + 1,
              deleted_at = NULL, updated_at = excluded.updated_at
            """, [
                .text(o.id), .text(o.kind.rawValue), o.isSick ? .text("sick") : .null, .opt(o.isSick ? o.sickFrom : nil),
                .date(o.start), .date(o.end), .opt(note), .opt(o.base?.id), .opt(o.base?.start), .opt(o.base?.end), now, now,
            ])
    }

    /// Krank für die ganze Schicht (`from == nil`) oder ab einer Uhrzeit.
    public func markSick(_ s: Shift, from: Date?, note: String? = nil) throws {
        let text = note ?? s.note
        if let mine = s.own {
            let kind: OwnShift.Kind = mine.kind == .added ? .added : from == nil ? .off : .changed
            try saveOwnShift(OwnShift(id: mine.id, kind: kind, start: s.start, end: s.fullEnd, isSick: true, sickFrom: from, note: text))
        } else {
            try saveOwnShift(OwnShift(
                id: Self.newId(), kind: from == nil ? .off : .changed, start: s.start, end: s.end, isSick: true, sickFrom: from, note: text,
                base: .init(id: s.id, start: s.start, end: s.end)
            ))
        }
    }

    /// Eigenen Eintrag entfernen, der Plan gilt wieder.
    public func removeOwnShift(_ id: String) throws { try db.run("DELETE FROM own_shift WHERE id = ?", [.text(id)]) }

    /// „Meine behalten“: die neue Plan-Zeit wird zur Bezugszeit, der Hinweis verschwindet.
    public func keepOwnShift(_ id: String, over c: Shift.Conflict) throws {
        try db.run("""
            UPDATE own_shift SET kind = CASE WHEN kind = 'added' THEN 'changed' ELSE kind END,
              base_shift_id = ?, base_starts_at = ?, base_ends_at = ?, updated_at = ? WHERE id = ?
            """, [.text(c.planShiftId), .date(c.start), .date(c.end), .date(Date()), .text(id)])
    }

    // MARK: Vorlagen

    public func templates() throws -> [ShiftTemplate] {
        try db.rows("SELECT * FROM shift_template ORDER BY start_time, end_time, position").compactMap { r in
            guard let id = r.string("id"), let label = r.string("label"), let s = r.string("start_time"), let e = r.string("end_time") else { return nil }
            return ShiftTemplate(id: id, label: label, slot: Slot(start: s, end: e))
        }
    }

    public func saveTemplate(_ t: ShiftTemplate) throws {
        let label = String(t.label.trimmingCharacters(in: .whitespacesAndNewlines).prefix(20))
        try db.run("""
            INSERT INTO shift_template (id, label, start_time, end_time, position, updated_at)
            VALUES (?, ?, ?, ?, (SELECT COALESCE(MAX(position), -1) + 1 FROM shift_template), ?)
            ON CONFLICT(id) DO UPDATE SET label = excluded.label, start_time = excluded.start_time, end_time = excluded.end_time, updated_at = excluded.updated_at
            """, [.text(t.id), .text(label), .text(t.slot.start), .text(t.slot.end), .date(Date())])
    }

    public func deleteTemplate(_ id: String) throws { try db.run("DELETE FROM shift_template WHERE id = ?", [.text(id)]) }

    // MARK: Zeiten

    public func events() throws -> [TimeEvent] {
        try db.rows("SELECT * FROM time_event ORDER BY occurred_at, id").compactMap { r in
            guard let id = r.string("id"), let type = r.string("type").flatMap(TimeEventType.init), let at = r.date("occurred_at") else { return nil }
            return TimeEvent(id: id, type: type, at: at, source: r.string("source") ?? "app", shiftId: r.string("shift_id"), replacesId: r.string("replaces_event_id"), deletedAt: r.date("deleted_at"))
        }
    }

    public func add(_ events: [TimeEvent]) throws {
        try db.transaction {
            for e in events {
                try db.run("""
                    INSERT OR IGNORE INTO time_event (id, type, occurred_at, source, shift_id, replaces_event_id, created_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?)
                    """, [.text(e.id), .text(e.type.rawValue), .date(e.at), .text(e.source), .opt(e.shiftId), .opt(e.replacesId), .date(Date())])
            }
        }
    }

    /// Löscht einen Eintrag samt der Einträge, die er ersetzt hat (sonst tauchten die alten wieder auf).
    public func deleteEvent(_ id: String) throws {
        try db.transaction {
            var next: String? = id
            while let current = next {
                next = try db.rows("SELECT replaces_event_id FROM time_event WHERE id = ? AND deleted_at IS NULL", [.text(current)]).first?.string("replaces_event_id")
                try db.run("UPDATE time_event SET deleted_at = ? WHERE id = ?", [.date(Date()), .text(current)])
            }
        }
    }

    // MARK: Logbuch

    private func image(_ r: SQLRow) -> LogImage? {
        guard let id = r.string("id"), let entry = r.string("entry_id"), let file = r.string("storage_key") else { return nil }
        return LogImage(id: id, entryId: entry, file: file, width: r.int("width"), height: r.int("height"))
    }

    public func logEntries() throws -> [LogSummary] {
        let images = Dictionary(grouping: try db.rows("SELECT * FROM log_image ORDER BY entry_id, position").compactMap(image), by: \.entryId)
        var texts: [String: [String]] = [:]
        for r in try db.rows("SELECT entry_id, text FROM log_note WHERE text <> '' ORDER BY created_at") {
            if let id = r.string("entry_id"), let t = r.string("text") { texts[id, default: []].append(t) }
        }
        return try db.rows("SELECT * FROM log_entry ORDER BY created_at DESC").compactMap { r in
            guard let id = r.string("id"), let created = r.date("created_at") else { return nil }
            let plain = NoteText.plain((texts[id] ?? []).joined(separator: "\n"))
            let preview = plain.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return LogSummary(id: id, title: r.string("title") ?? "", createdAt: created, images: images[id] ?? [], preview: preview)
        }
    }

    public func logEntry(_ id: String) throws -> LogEntry? {
        guard let r = try db.rows("SELECT * FROM log_entry WHERE id = ?", [.text(id)]).first, let created = r.date("created_at") else { return nil }
        let notes = try db.rows("SELECT * FROM log_note WHERE entry_id = ? ORDER BY created_at, rowid", [.text(id)]).compactMap { n -> LogNote? in
            guard let nid = n.string("id") else { return nil }
            return LogNote(id: nid, imageId: n.string("image_id"), text: n.string("text") ?? "", updatedAt: n.date("updated_at") ?? created)
        }
        let images = try db.rows("SELECT * FROM log_image WHERE entry_id = ? ORDER BY position", [.text(id)]).compactMap(image)
        return LogEntry(id: id, title: r.string("title") ?? "", createdAt: created, images: images, notes: notes)
    }

    public func createLogEntry() throws -> String {
        let id = Self.newId()
        let now = SQLValue.date(Date())
        try db.transaction {
            try db.run("INSERT INTO log_entry (id, title, created_at, updated_at) VALUES (?, '', ?, ?)", [.text(id), now, now])
            _ = try addNote(to: id, imageId: nil)
        }
        return id
    }

    @discardableResult
    public func addNote(to entryId: String, imageId: String?) throws -> String {
        let id = Self.newId()
        let now = SQLValue.date(Date())
        try db.run("INSERT INTO log_note (id, entry_id, image_id, text, created_at, updated_at) VALUES (?, ?, ?, '', ?, ?)", [.text(id), .text(entryId), .opt(imageId), now, now])
        return id
    }

    public func setTitle(_ title: String, of entryId: String) throws {
        try db.run("UPDATE log_entry SET title = ?, updated_at = ? WHERE id = ?", [.text(title), .date(Date()), .text(entryId)])
    }

    public func setText(_ text: String, ofNote id: String) throws {
        let now = SQLValue.date(Date())
        try db.run("UPDATE log_note SET text = ?, updated_at = ? WHERE id = ?", [.text(text), now, .text(id)])
        try db.run("UPDATE log_entry SET updated_at = ? WHERE id = (SELECT entry_id FROM log_note WHERE id = ?)", [now, .text(id)])
    }

    public func addImage(to entryId: String, file: String, width: Int, height: Int) throws {
        try db.run("""
            INSERT INTO log_image (id, entry_id, position, storage_key, width, height, created_at)
            VALUES (?, ?, (SELECT COALESCE(MAX(position), -1) + 1 FROM log_image WHERE entry_id = ?), ?, ?, ?, ?)
            """, [.text(Self.newId()), .text(entryId), .text(entryId), .text(file), .int(width), .int(height), .date(Date())])
        try db.run("UPDATE log_entry SET updated_at = ? WHERE id = ?", [.date(Date()), .text(entryId)])
    }

    /// Gibt den Dateinamen zurück, damit die Datei entfernt werden kann. Notizen zum Bild bleiben.
    public func deleteImage(_ id: String) throws -> String? {
        guard let r = try db.rows("SELECT storage_key, entry_id FROM log_image WHERE id = ?", [.text(id)]).first else { return nil }
        try db.run("DELETE FROM log_image WHERE id = ?", [.text(id)])
        try db.run("UPDATE log_entry SET updated_at = ? WHERE id = ?", [.date(Date()), .opt(r.string("entry_id"))])
        return r.string("storage_key")
    }

    /// Gibt die Dateinamen der Bilder zurück.
    public func deleteLogEntry(_ id: String) throws -> [String] {
        let files = try db.rows("SELECT storage_key FROM log_image WHERE entry_id = ?", [.text(id)]).compactMap { $0.string("storage_key") }
        try db.run("DELETE FROM log_entry WHERE id = ?", [.text(id)])
        return files
    }

    // MARK: Plan-Fotos

    public func planPhotos() throws -> [PlanPhoto] {
        try db.rows("SELECT * FROM own_plan_photo ORDER BY week_start DESC, created_at DESC").compactMap { r in
            guard let id = r.string("id"), let week = r.string("week_start"), let file = r.string("file") else { return nil }
            var row: ClosedRange<Double>?
            if let a = r.double("row_y0"), let b = r.double("row_y1"), a < b { row = a...b }
            return PlanPhoto(id: id, weekStart: week, file: file, width: max(1, r.int("width") ?? 1), height: max(1, r.int("height") ?? 1), createdAt: r.date("created_at") ?? Date(), maskRight: r.double("mask_right"), row: row)
        }
    }

    public func addPlanPhoto(_ p: PlanPhoto) throws {
        try db.run("""
            INSERT INTO own_plan_photo (id, week_start, file, width, height, created_at, mask_right, row_y0, row_y1) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, [.text(p.id), .text(p.weekStart), .text(p.file), .int(p.width), .int(p.height), .date(p.createdAt), .opt(p.maskRight), .opt(p.row?.lowerBound), .opt(p.row?.upperBound)])
    }

    public func deletePlanPhoto(_ id: String) throws { try db.run("DELETE FROM own_plan_photo WHERE id = ?", [.text(id)]) }

    // MARK: Erinnerung

    public func reminderSetting() throws -> ReminderSetting {
        guard let r = try db.rows("SELECT * FROM reminder_setting WHERE id = 1").first else { return ReminderSetting() }
        return ReminderSetting(enabled: r.int("enabled") != 0, leadMinutes: r.int("lead_minutes") ?? 120, asAlarm: r.int("as_alarm") == 1, appLock: r.int("app_lock") == 1, wakes: r.int("wakes") == 1, wakeLeadMinutes: r.int("wake_lead_minutes") ?? 90)
    }

    public func save(_ s: ReminderSetting) throws {
        try db.run("""
            INSERT INTO reminder_setting (id, enabled, lead_minutes, as_alarm, app_lock, wakes, wake_lead_minutes) VALUES (1, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET enabled = excluded.enabled, lead_minutes = excluded.lead_minutes, as_alarm = excluded.as_alarm, app_lock = excluded.app_lock,
              wakes = excluded.wakes, wake_lead_minutes = excluded.wake_lead_minutes
            """, [.bool(s.enabled), .int(Reminders.clampLead(s.leadMinutes)), .bool(s.asAlarm), .bool(s.appLock), .bool(s.wakes), .int(Reminders.clampLead(s.wakeLeadMinutes))])
    }

    // MARK: Export und Löschen

    public func exportData(appName: String, now: Date = Date()) throws -> ExportData {
        let far = Date(timeIntervalSince1970: 7_258_118_400)
        let shifts = try self.shifts(from: Date(timeIntervalSince1970: 0), to: far).map { s in
            ExportData.ShiftRow(id: s.id, startsAt: Dates.iso(s.start), endsAt: Dates.iso(s.end), note: s.note, status: s.own?.isSick == true ? "krank" : s.isCancelled ? "entfällt" : "geplant", origin: s.own == nil ? "plan" : "eigen")
        }
        let entries = try logEntries().compactMap { try logEntry($0.id) }.map { e in
            ExportData.EntryRow(id: e.id, title: e.title, createdAt: Dates.iso(e.createdAt), notes: e.notes.map { .init(id: $0.id, imageId: $0.imageId, text: $0.text, updatedAt: Dates.iso($0.updatedAt)) })
        }
        return ExportData(exportedAt: Dates.iso(now), appName: appName, shifts: shifts, timeEvents: try events().map(ExportData.EventRow.init), logEntries: entries, reminder: try reminderSetting())
    }

    /// Löscht alles bis auf die Vorlagen und gibt die Bilddateien zurück, die zu entfernen sind.
    public func eraseAll() throws -> [String] {
        let files = try db.rows("SELECT storage_key AS f FROM log_image UNION ALL SELECT file AS f FROM own_plan_photo").compactMap { $0.string("f") }
        try db.transaction {
            for table in ["shift", "own_shift", "time_event", "log_note", "log_image", "log_entry", "own_plan_photo", "reminder_setting", "sync_queue", "admin_alias", "meta"] {
                try db.run("DELETE FROM \(table)")
            }
            try setMeta("native_v1", Dates.iso(Date()))
        }
        return files
    }
}
