/// Tabellen und ihre Schritte von Version zu Version (`PRAGMA user_version`).
///
/// Schritte 1–7 stammen aus der früheren React-Native-App und bleiben unverändert: Wer von dort
/// aktualisiert, behält seine Daten. Neue Schritte nur hinten anhängen.
enum Schema {
    static let migrations: [String] = [
        // 1 – Grundgerüst
        """
        CREATE TABLE IF NOT EXISTS meta (
          key TEXT PRIMARY KEY NOT NULL,
          value TEXT
        );

        CREATE TABLE IF NOT EXISTS shift (
          id TEXT PRIMARY KEY NOT NULL,
          employee_code TEXT NOT NULL,
          starts_at TEXT NOT NULL,
          ends_at TEXT NOT NULL,
          note TEXT,
          status TEXT NOT NULL DEFAULT 'planned' CHECK (status IN ('planned','changed','cancelled')),
          version INTEGER NOT NULL DEFAULT 1,
          updated_at TEXT NOT NULL
        );
        CREATE INDEX IF NOT EXISTS shift_starts_at ON shift(starts_at);

        CREATE TABLE IF NOT EXISTS time_event (
          id TEXT PRIMARY KEY NOT NULL,
          type TEXT NOT NULL CHECK (type IN ('shift_start','break_start','break_end','shift_end')),
          occurred_at TEXT NOT NULL,
          source TEXT NOT NULL CHECK (source IN ('app','widget','manual')),
          shift_id TEXT,
          replaces_event_id TEXT,
          deleted_at TEXT,
          created_at TEXT NOT NULL
        );
        CREATE INDEX IF NOT EXISTS time_event_occurred_at ON time_event(occurred_at);

        CREATE TABLE IF NOT EXISTS log_entry (
          id TEXT PRIMARY KEY NOT NULL,
          title TEXT NOT NULL DEFAULT '',
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        );

        CREATE TABLE IF NOT EXISTS log_image (
          id TEXT PRIMARY KEY NOT NULL,
          entry_id TEXT NOT NULL REFERENCES log_entry(id) ON DELETE CASCADE,
          position INTEGER NOT NULL,
          storage_key TEXT NOT NULL,
          width INTEGER,
          height INTEGER,
          created_at TEXT NOT NULL
        );
        CREATE INDEX IF NOT EXISTS log_image_entry ON log_image(entry_id, position);

        CREATE TABLE IF NOT EXISTS log_note (
          id TEXT PRIMARY KEY NOT NULL,
          entry_id TEXT NOT NULL REFERENCES log_entry(id) ON DELETE CASCADE,
          image_id TEXT REFERENCES log_image(id) ON DELETE SET NULL,
          text TEXT NOT NULL DEFAULT '',
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        );
        CREATE INDEX IF NOT EXISTS log_note_entry ON log_note(entry_id, created_at);

        CREATE TABLE IF NOT EXISTS reminder_setting (
          id INTEGER PRIMARY KEY CHECK (id = 1),
          enabled INTEGER NOT NULL DEFAULT 1,
          lead_minutes INTEGER NOT NULL DEFAULT 120,
          as_alarm INTEGER NOT NULL DEFAULT 0,
          app_lock INTEGER NOT NULL DEFAULT 0
        );

        -- Ausgehende Änderungen für Phase 2 (Supabase). Nur Zeit-Ereignisse und Notiztexte.
        CREATE TABLE IF NOT EXISTS sync_queue (
          seq INTEGER PRIMARY KEY AUTOINCREMENT,
          entity TEXT NOT NULL CHECK (entity IN ('time_event','log_entry','log_note')),
          entity_id TEXT NOT NULL,
          op TEXT NOT NULL CHECK (op IN ('upsert','delete')),
          created_at TEXT NOT NULL,
          attempts INTEGER NOT NULL DEFAULT 0
        );
        """,
        // 2 – Namens-Zuordnung der früheren Admin-Version (wird nicht mehr benutzt)
        """
        CREATE TABLE IF NOT EXISTS admin_alias (
          employee_id TEXT PRIMARY KEY NOT NULL,
          code TEXT NOT NULL,
          display_name TEXT NOT NULL,
          updated_at TEXT NOT NULL
        );
        """,
        // 3 – Schicht-Vorlagen
        """
        CREATE TABLE IF NOT EXISTS shift_template (
          id TEXT PRIMARY KEY NOT NULL,
          label TEXT NOT NULL,
          start_time TEXT NOT NULL,
          end_time TEXT NOT NULL,
          position INTEGER NOT NULL,
          updated_at TEXT NOT NULL
        );
        INSERT OR IGNORE INTO shift_template (id, label, start_time, end_time, position, updated_at) VALUES
          ('tpl-frueh', 'Früh', '06:00', '14:00', 0, strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
          ('tpl-mittel', 'Mittel', '10:00', '18:00', 1, strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
          ('tpl-spaet-1', 'Spät', '13:15', '21:10', 2, strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
          ('tpl-spaet-2', 'Spät', '13:30', '21:15', 3, strftime('%Y-%m-%dT%H:%M:%fZ', 'now')),
          ('tpl-spaet-3', 'Spät', '13:45', '21:15', 4, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'));
        """,
        // 4 – eigene Schichten
        """
        CREATE TABLE IF NOT EXISTS own_shift (
          id TEXT PRIMARY KEY NOT NULL,
          kind TEXT NOT NULL CHECK (kind IN ('added','changed','off')),
          starts_at TEXT NOT NULL,
          ends_at TEXT NOT NULL,
          note TEXT,
          base_shift_id TEXT,
          base_starts_at TEXT,
          base_ends_at TEXT,
          version INTEGER NOT NULL DEFAULT 1,
          deleted_at TEXT,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          dirty INTEGER NOT NULL DEFAULT 1
        );
        CREATE INDEX IF NOT EXISTS own_shift_starts_at ON own_shift(starts_at);
        """,
        // 5 – Fotos vom Schichtplan
        """
        CREATE TABLE IF NOT EXISTS own_plan_photo (
          id TEXT PRIMARY KEY NOT NULL,
          week_start TEXT NOT NULL,
          file TEXT NOT NULL,
          width INTEGER NOT NULL,
          height INTEGER NOT NULL,
          created_at TEXT NOT NULL
        );
        CREATE INDEX IF NOT EXISTS own_plan_photo_week ON own_plan_photo(week_start DESC, created_at DESC);
        """,
        // 6 – krank
        """
        ALTER TABLE own_shift ADD COLUMN reason TEXT CHECK (reason IN ('sick'));
        """,
        // 7 – krank während der Schicht
        """
        ALTER TABLE own_shift ADD COLUMN sick_from TEXT;
        """,
        // 8 – eigene Zeile im Plan-Foto, damit sie hervorgehoben werden kann
        """
        ALTER TABLE own_plan_photo ADD COLUMN mask_right REAL;
        ALTER TABLE own_plan_photo ADD COLUMN row_y0 REAL;
        ALTER TABLE own_plan_photo ADD COLUMN row_y1 REAL;
        """,
        // 9 – etwas Luft um die Zeile in schon gespeicherten Fotos; neue Fotos bringen sie mit (`PlanPhotoLayout.marker`)
        """
        UPDATE own_plan_photo SET
          row_y0 = MAX(0, row_y0 - MIN(0.2 * (row_y1 - row_y0), 0.0083 * width / height)),
          row_y1 = MIN(1, row_y1 + MIN(0.2 * (row_y1 - row_y0), 0.0083 * width / height))
        WHERE row_y0 IS NOT NULL AND row_y1 IS NOT NULL AND height > 0;
        """,
        // 10 – Wecker. Neue Nutzer starten in Grau mit weißem Bären; wer die App schon benutzt und nie gewählt hat, behält beides in Blau
        """
        ALTER TABLE reminder_setting ADD COLUMN wakes INTEGER NOT NULL DEFAULT 0;
        ALTER TABLE reminder_setting ADD COLUMN wake_lead_minutes INTEGER NOT NULL DEFAULT 90;
        INSERT OR IGNORE INTO meta (key, value)
          SELECT d.key, d.value FROM (SELECT 'theme' AS key, 'blue' AS value UNION ALL SELECT 'bear_color', 'sky') d
          WHERE EXISTS (SELECT 1 FROM meta WHERE key = 'plan_name') OR EXISTS (SELECT 1 FROM shift);
        """,
    ]

    static func migrate(_ db: Database) throws {
        try db.execute("PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON;")
        var version = try db.rows("PRAGMA user_version").first?.int("user_version") ?? 0
        while version < migrations.count {
            let sql = migrations[version]
            version += 1
            let next = version
            try db.transaction {
                try db.execute(sql)
                try db.execute("PRAGMA user_version = \(next)")
            }
        }
    }
}
