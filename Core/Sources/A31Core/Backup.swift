import Foundation

public enum BackupError: Error, Equatable {
    case notABackup, damaged, newerVersion, tooLarge

    public var message: String {
        switch self {
        case .notABackup: return "Das ist keine Sicherung aus A31."
        case .damaged: return "Die Datei ist beschädigt oder nicht vollständig angekommen. Bitte noch einmal senden."
        case .newerVersion: return "Die Datei kommt aus einer neueren Version. Bitte zuerst A31 aktualisieren."
        case .tooLarge: return "Die Datei wäre zu groß. Bitte ohne Bilder exportieren."
        }
    }
}

/// Umzug auf ein anderes iPhone: alles in einer Datei (`.a31`), die man teilen und in A31 öffnen kann.
///
/// Aufbau (ZIP): `daten.json` mit allen Tabellen, dazu `bilder/<Dateiname>`.
/// Die Datei ist nicht verschlüsselt. Die App weist vor dem Teilen darauf hin.
public enum Backup {
    public static let fileExtension = "a31"
    static let format = "a31.backup"
    static let version = 1

    public struct Info: Equatable {
        public var name: String?
        public var createdAt: Date?
        public var shifts: Int
        public var timeEvents: Int
        public var logEntries: Int
        public var images: Int
    }

    public struct ImportResult: Equatable {
        public var shifts = 0
        public var timeEvents = 0
        public var logEntries = 0
        public var images = 0
        public var isEmpty: Bool { shifts + timeEvents + logEntries + images == 0 }
    }

    /// Feste Liste: Nur diese Tabellen und Spalten werden geschrieben und gelesen.
    static let tables: [(name: String, columns: [String])] = [
        ("shift", ["id", "employee_code", "starts_at", "ends_at", "note", "status", "version", "updated_at"]),
        ("own_shift", ["id", "kind", "starts_at", "ends_at", "note", "base_shift_id", "base_starts_at", "base_ends_at", "version", "deleted_at", "created_at", "updated_at", "reason", "sick_from"]),
        ("shift_template", ["id", "label", "start_time", "end_time", "position", "updated_at"]),
        ("time_event", ["id", "type", "occurred_at", "source", "shift_id", "replaces_event_id", "deleted_at", "created_at"]),
        ("log_entry", ["id", "title", "created_at", "updated_at"]),
        ("log_image", ["id", "entry_id", "position", "storage_key", "width", "height", "created_at"]),
        ("log_note", ["id", "entry_id", "image_id", "text", "created_at", "updated_at"]),
        ("own_plan_photo", ["id", "week_start", "file", "width", "height", "created_at", "mask_right", "row_y0", "row_y1"]),
    ]

    private static let fileColumn = ["log_image": "storage_key", "own_plan_photo": "file"]

    struct Content: Codable {
        var format: String
        var version: Int
        var createdAt: String
        var name: String?
        var reminder: Reminder?
        var tables: [String: [[String: Value]]]

        struct Reminder: Codable {
            var enabled: Bool
            var leadMinutes: Int
            var asAlarm: Bool
        }
    }

    enum Value: Codable {
        case text(String), int(Int), real(Double)

        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let s = try? c.decode(String.self) { self = .text(s) } else if let i = try? c.decode(Int.self) { self = .int(i) } else { self = .real(try c.decode(Double.self)) }
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.singleValueContainer()
            switch self {
            case .text(let s): try c.encode(s)
            case .int(let i): try c.encode(i)
            case .real(let d): try c.encode(d)
            }
        }

        var sql: SQLValue {
            switch self {
            case .text(let s): return .text(s)
            case .int(let i): return .int(i)
            case .real(let d): return .real(d)
            }
        }

        var string: String? { if case .text(let s) = self { return s } else { return nil } }
    }

    /// Dateinamen aus fremden Dateien nie ungeprüft als Pfad benutzen.
    static func isSafe(_ file: String) -> Bool {
        !file.isEmpty && file.count <= 120 && !file.hasPrefix(".")
            && file.unicodeScalars.allSatisfy { ("a"..."z").contains($0) || ("A"..."Z").contains($0) || ("0"..."9").contains($0) || "-_.".unicodeScalars.contains($0) }
    }

    // MARK: Schreiben

    public static func write(_ store: Store, images folder: URL, to url: URL, withImages: Bool = true, now: Date = Date()) throws {
        var content = Content(format: format, version: version, createdAt: Dates.iso(now), name: try store.planName(), reminder: nil, tables: [:])
        let r = try store.reminderSetting()
        content.reminder = .init(enabled: r.enabled, leadMinutes: r.leadMinutes, asAlarm: r.asAlarm)
        var files: [String] = []
        for t in tables {
            if !withImages, fileColumn[t.name] != nil { continue }
            var rows: [[String: Value]] = []
            for row in try store.db.rows("SELECT \(t.columns.joined(separator: ", ")) FROM \(t.name)") {
                if let column = fileColumn[t.name], let file = row.string(column), !file.hasPrefix("demo:") {
                    guard isSafe(file), FileManager.default.fileExists(atPath: folder.appendingPathComponent(file).path) else { continue }
                    files.append(file)
                }
                rows.append(row.values.compactMapValues { v in
                    switch v {
                    case .text(let s): return .text(s)
                    case .int(let i): return .int(i)
                    case .real(let d): return .real(d)
                    case .null: return nil
                    }
                })
            }
            content.tables[t.name] = rows
        }
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        do {
            let zip = try Zip.Writer(url: url)
            try zip.add("daten.json", try enc.encode(content))
            for f in Set(files).sorted() { try zip.add("bilder/\(f)", try Data(contentsOf: folder.appendingPathComponent(f))) }
            try zip.finish()
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    // MARK: Lesen

    private static func open(_ url: URL) throws -> (Zip.Reader, Content) {
        let zip = try Zip.Reader(url: url)
        guard let json = try zip.data("daten.json") else { throw BackupError.notABackup }
        struct Head: Decodable { var format: String; var version: Int }
        guard let head = try? JSONDecoder().decode(Head.self, from: json), head.format == format else { throw BackupError.notABackup }
        guard head.version <= version else { throw BackupError.newerVersion }
        guard let content = try? JSONDecoder().decode(Content.self, from: json) else { throw BackupError.damaged }
        return (zip, content)
    }

    /// Was steckt drin? Für die Rückfrage vor dem Import.
    public static func inspect(_ url: URL) throws -> Info {
        let (_, c) = try open(url)
        func count(_ t: String) -> Int { c.tables[t]?.count ?? 0 }
        return Info(name: c.name, createdAt: Dates.parseISO(c.createdAt), shifts: count("shift") + (c.tables["own_shift"]?.filter { $0["kind"]?.string == "added" }.count ?? 0), timeEvents: count("time_event"), logEntries: count("log_entry"), images: count("log_image") + count("own_plan_photo"))
    }

    /// Fügt die Sicherung hinzu. Es wird nichts gelöscht: Gleiche Einträge gibt es nicht doppelt,
    /// bei Unterschieden gilt der neuere Stand. Schlägt etwas fehl, bleibt alles wie vorher.
    public static func restore(_ url: URL, into store: Store, images folder: URL) throws -> ImportResult {
        let (zip, content) = try open(url)
        var result = ImportResult()
        var written: [URL] = []
        let db = store.db
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try db.transaction {
                for t in tables {
                    var rows = content.tables[t.name] ?? []
                    if t.name == "shift" { rows = try newerWeeks(rows, db) }
                    for row in rows {
                        guard let id = row["id"]?.string, try isValid(row, in: t.name, db) else { continue }
                        let old = try db.rows("SELECT * FROM \(t.name) WHERE id = ?", [.text(id)]).first
                        if let old {
                            // Ereignisse und Bilder ändern sich nie, nur ihr Löschen kommt dazu
                            if t.name == "time_event", old.string("deleted_at") == nil, let gone = row["deleted_at"]?.string {
                                try db.run("UPDATE time_event SET deleted_at = ? WHERE id = ?", [.text(gone), .text(id)])
                            }
                            guard t.columns.contains("updated_at"), let theirs = row["updated_at"]?.string, theirs > (old.string("updated_at") ?? "") else { continue }
                        }
                        if let column = fileColumn[t.name], let file = row[column]?.string, !file.hasPrefix("demo:") {
                            guard isSafe(file), let data = try zip.data("bilder/\(file)") else { continue }
                            let target = folder.appendingPathComponent(file)
                            if !FileManager.default.fileExists(atPath: target.path) {
                                try data.write(to: target, options: .atomic)
                                written.append(target)
                            }
                            result.images += 1
                        }
                        let columns = t.columns.filter { row[$0] != nil }
                        let missing = t.columns.filter { row[$0] == nil }
                        let updates = columns.filter { $0 != "id" }.map { "\($0) = excluded.\($0)" } + (old == nil ? [] : missing.map { "\($0) = NULL" })
                        // Pflichtfelder, die fehlen, lässt SQLite nicht zu: Der ganze Import wird dann zurückgenommen
                        try db.run("""
                            INSERT INTO \(t.name) (\(columns.joined(separator: ", "))) VALUES (\(columns.map { _ in "?" }.joined(separator: ", ")))
                            ON CONFLICT(id) DO UPDATE SET \(updates.joined(separator: ", "))
                            """, columns.map { row[$0]!.sql })
                        guard old == nil else { continue }
                        switch t.name {
                        case "shift": result.shifts += 1
                        case "own_shift" where row["kind"]?.string == "added" && row["deleted_at"] == nil: result.shifts += 1
                        case "time_event" where row["deleted_at"] == nil: result.timeEvents += 1
                        case "log_entry": result.logEntries += 1
                        default: break
                        }
                    }
                }
                try db.run("UPDATE own_shift SET dirty = 0")
                // Name und Erinnerung nur, wenn dieses iPhone noch neu ist
                if try store.planName() == nil {
                    if let name = content.name { try store.setName(name) }
                    if let r = content.reminder {
                        var mine = try store.reminderSetting()
                        mine.enabled = r.enabled
                        mine.leadMinutes = r.leadMinutes
                        mine.asAlarm = r.asAlarm
                        try store.save(mine)
                    }
                }
            }
        } catch {
            for f in written { try? FileManager.default.removeItem(at: f) }
            throw error is BackupError ? error : BackupError.damaged
        }
        return result
    }

    /// Eine Woche kommt immer aus einem Guss, sonst stünden zwei Stände desselben Plans nebeneinander.
    private static func newerWeeks(_ rows: [[String: Value]], _ db: Database) throws -> [[String: Value]] {
        var weeks: [DayKey: [[String: Value]]] = [:]
        for r in rows {
            guard let start = r["starts_at"]?.string.flatMap(Dates.parseISO) else { continue }
            weeks[Dates.monday(of: Dates.dayKey(start)), default: []].append(r)
        }
        var out: [[String: Value]] = []
        for (monday, list) in weeks {
            let span: [SQLValue] = [.date(Dates.startOfDay(monday)), .date(Dates.startOfDay(Dates.addDays(monday, 7)))]
            let mine = try db.rows("SELECT MAX(updated_at) AS m FROM shift WHERE starts_at >= ? AND starts_at < ?", span).first?.string("m")
            let theirs = list.compactMap { $0["updated_at"]?.string }.max() ?? ""
            if let mine {
                guard theirs > mine else { continue }
                try db.run("DELETE FROM shift WHERE starts_at >= ? AND starts_at < ?", span)
            }
            out += list
        }
        return out
    }

    /// Zahlen müssen in einem sinnvollen Bereich liegen, Zeitangaben lesbar sein, Bilder und Notizen brauchen ihren Eintrag.
    private static func isValid(_ row: [String: Value], in table: String, _ db: Database) throws -> Bool {
        for value in row.values {
            switch value {
            case .int(let i): guard (-1_000_000...1_000_000).contains(i) else { return false }
            case .real(let d): guard (-1_000_000...1_000_000).contains(d) else { return false }
            case .text: break
            }
        }
        for (key, value) in row where key.hasSuffix("_at") || key == "sick_from" {
            guard let s = value.string, Dates.parseISO(s) != nil else { return false }
        }
        if table == "log_image" || table == "log_note" {
            guard let entry = row["entry_id"]?.string, try !db.rows("SELECT 1 AS x FROM log_entry WHERE id = ?", [.text(entry)]).isEmpty else { return false }
        }
        if table == "log_note", let image = row["image_id"]?.string {
            return try !db.rows("SELECT 1 AS x FROM log_image WHERE id = ?", [.text(image)]).isEmpty
        }
        return true
    }
}
