import XCTest
@testable import A31Core

final class StoreTests: XCTestCase {
    var dir: URL!
    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: images("a"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: images("b"), withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    func images(_ n: String) -> URL { dir.appendingPathComponent("img-\(n)") }
    func store(_ n: String = "a") throws -> Store { try Store(path: dir.appendingPathComponent("\(n).db").path) }
    func found(_ day: DayKey, _ a: String, _ b: String) -> GfosPlan.FoundShift { .init(date: day, slot: Slot(start: a, end: b), hours: nil, check: .ok) }
    let mon = "2026-11-16"
    func week(_ s: Store) throws -> [Shift] { try s.shifts(from: Dates.startOfDay(mon), to: Dates.startOfDay(Dates.addDays(mon, 7))) }

    /// Eine Datenbank im Stand der alten App (Schritt 7) mit Online-Konto.
    func testAdoptsDataOfPreviousApp() throws {
        let path = dir.appendingPathComponent("old.db").path
        do {
            let db = try Database(path: path)
            for sql in Schema.migrations.prefix(7) { try db.execute(sql) }
            try db.execute("PRAGMA user_version = 7")
            try db.execute("""
                INSERT INTO meta VALUES ('app_mode','live'),('account_id','acc'),('display_name','Max'),('own_cursor_own_shift','x'),('last_sync_at','x');
                INSERT INTO shift VALUES ('srv-1','MA-1','2026-11-16T05:00:00.000Z','2026-11-16T13:00:00.000Z','Kasse','planned',3,'2026-11-10T00:00:00.000Z');
                INSERT INTO own_shift (id,kind,starts_at,ends_at,base_shift_id,base_starts_at,base_ends_at,created_at,updated_at,reason)
                  VALUES ('o1','off','2026-11-16T05:00:00.000Z','2026-11-16T13:00:00.000Z','srv-1','2026-11-16T05:00:00.000Z','2026-11-16T13:00:00.000Z','2026-11-10T00:00:00.000Z','2026-11-10T00:00:00.000Z','sick');
                INSERT INTO time_event VALUES ('t1','shift_start','2026-11-16T05:01:00.000Z','app',NULL,NULL,NULL,'2026-11-16T05:01:00.000Z');
                INSERT INTO log_entry VALUES ('l1','Meins','2026-11-16T05:01:00.000Z','2026-11-16T05:01:00.000Z');
                INSERT INTO sync_queue (entity,entity_id,op,created_at) VALUES ('log_entry','l1','upsert','x');
                """)
        }
        let s = try Store(path: path)
        XCTAssertTrue(try s.adoptPreviousApp())
        XCTAssertFalse(try s.adoptPreviousApp())
        XCTAssertNil(try s.planName()) // wird beim Start abgefragt
        XCTAssertEqual(try week(s).first?.own?.isSick, true)
        XCTAssertEqual(try s.events().count, 1)
        XCTAssertEqual(try s.logEntries().map(\.title), ["Meins"])
        XCTAssertNil(try s.meta("account_id"))
        XCTAssertNil(try s.meta("own_cursor_own_shift"))
        XCTAssertEqual(try s.db.rows("SELECT * FROM sync_queue").count, 0)
        // neues Foto derselben Woche: „krank“ bleibt an der neuen Plan-Schicht
        try s.importWeek(mon, shifts: [found(mon, "06:00", "14:00"), found("2026-11-18", "13:45", "21:10")])
        XCTAssertEqual(try week(s).map(\.isCancelled), [true, false])
    }

    func testDemoDataIsRemovedButOwnEntriesStay() throws {
        let s = try store()
        try s.setMeta("seeded_v1", "x")
        try s.db.execute("""
            INSERT INTO shift VALUES ('d','MA-7Q4K','2026-11-16T05:00:00.000Z','2026-11-16T13:00:00.000Z',NULL,'planned',1,'x');
            INSERT INTO log_entry VALUES ('demo','Kassenschulung','2026-11-16T05:00:00.000Z','2026-11-16T05:00:00.000Z'),('mine','Kassenschulung','2026-11-16T05:00:00.000Z','2026-11-17T05:00:00.000Z');
            """)
        try s.adoptPreviousApp()
        XCTAssertEqual(try week(s), [])
        XCTAssertEqual(try s.logEntries().map(\.id), ["mine"])
    }

    func testImportWeekReplacesOnlyThatWeek() throws {
        let s = try store()
        XCTAssertEqual(try s.importWeek(mon, shifts: [found(mon, "06:00", "14:00"), found("2026-11-18", "13:45", "21:10")]), 2)
        try s.importWeek("2026-11-23", shifts: [found("2026-11-23", "06:00", "14:00")])
        let first = try week(s)[0]
        try s.saveOwnShift(OwnShift(id: "o", kind: .changed, start: Dates.date(mon, "08:00"), end: Dates.date(mon, "16:00"), base: .init(id: first.id, start: first.start, end: first.end)))
        try s.importWeek(mon, shifts: [found(mon, "07:00", "15:00")])
        let now = try week(s)
        XCTAssertEqual(now.count, 1)
        XCTAssertEqual(Dates.time(now[0].start), "08:00")
        XCTAssertEqual(now[0].conflict.map { Dates.time($0.start) }, "07:00")
        try s.keepOwnShift("o", over: now[0].conflict!)
        XCTAssertNil(try week(s)[0].conflict)
        try s.importWeek(mon, shifts: [found(mon, "08:00", "16:00")]) // Plan sagt jetzt dasselbe
        XCTAssertNil(try week(s)[0].own)
        XCTAssertEqual(try s.shifts(from: Dates.startOfDay("2026-11-23"), to: Dates.startOfDay("2026-11-30")).count, 1)
    }

    func testSameScanKeepsVersionSoRemindersStay() throws {
        let s = try store()
        try s.importWeek(mon, shifts: [found(mon, "06:00", "14:00")])
        try s.importWeek(mon, shifts: [found(mon, "06:00", "14:00")])
        XCTAssertEqual(try week(s)[0].version, 1)
        try s.importWeek(mon, shifts: [found(mon, "06:00", "13:00")])
        XCTAssertEqual(try week(s)[0].version, 2)
    }

    func testSickThenBackToPlan() throws {
        let s = try store()
        try s.importWeek(mon, shifts: [found(mon, "06:00", "14:00")])
        try s.markSick(try week(s)[0], from: Dates.date(mon, "11:00"))
        var x = try week(s)[0]
        XCTAssertEqual(Dates.time(x.end), "11:00")
        try s.markSick(x, from: nil)
        x = try week(s)[0]
        XCTAssertTrue(x.isCancelled)
        XCTAssertEqual(Dates.time(x.end), "14:00")
        try s.removeOwnShift(x.own!.id)
        XCTAssertNil(try week(s)[0].own)
    }

    func testDeletingCorrectionRemovesWholeChain() throws {
        let s = try store()
        let d = Date()
        try s.add([TimeEvent(id: "a", type: .shiftStart, at: d), TimeEvent(id: "b", type: .shiftStart, at: d.addingTimeInterval(60), replacesId: "a"), TimeEvent(id: "c", type: .shiftStart, at: d.addingTimeInterval(120), replacesId: "b")])
        XCTAssertEqual(TrackingState.effective(try s.events()).map(\.id), ["c"])
        try s.deleteEvent("c")
        XCTAssertEqual(TrackingState.effective(try s.events()), [])
    }

    func testLogbookAndErase() throws {
        let s = try store()
        try s.setName("  Max   Mustermann ")
        XCTAssertEqual(try s.planName(), "Max Mustermann")
        XCTAssertEqual(try s.meta("display_name"), "Max")
        let id = try s.createLogEntry()
        XCTAssertTrue(try s.logEntries()[0].isEmpty)
        try s.setText("[ ] Milch\n---\nBrot", ofNote: try s.logEntry(id)!.notes[0].id)
        try s.addImage(to: id, file: "1.jpg", width: 4, height: 3)
        XCTAssertEqual(try s.logEntries()[0].preview, "Milch Brot")
        XCTAssertEqual(try s.eraseAll(), ["1.jpg"])
        XCTAssertNil(try s.planName())
        XCTAssertEqual(try s.logEntries(), [])
        XCTAssertEqual(try s.templates().count, 5)
    }

    func testCsv() throws {
        let s = try store()
        try s.importWeek(mon, shifts: [found(mon, "06:00", "14:00")])
        let id = try s.createLogEntry()
        try s.setText("Sagt \"hallo\"\nzweite; Zeile", ofNote: try s.logEntry(id)!.notes[0].id)
        let d = try s.exportData(appName: "A31")
        let lines = d.csv().components(separatedBy: "\r\n")
        XCTAssertEqual(lines[1], "schicht;2026-11-16;06:00;14:00;;plan;geplant;;2026-11-16T05:00:00.000Z;photo:2026-11-16T05:00:00.000Z")
        XCTAssertTrue(d.csv().contains("\"Sagt \"\"hallo\"\"\nzweite; Zeile\""))
        XCTAssertTrue(d.json().contains("keine offizielle Arbeitszeiterfassung"))
    }

    // MARK: Umzugsdatei

    func filled() throws -> Store {
        let s = try store("a")
        try s.setName("Max Mustermann")
        try s.save(ReminderSetting(leadMinutes: 60, asAlarm: true, appLock: true, wakes: true, wakeLeadMinutes: 45))
        try s.importWeek(mon, shifts: [found(mon, "06:00", "14:00"), found("2026-11-18", "13:45", "21:10")])
        try s.markSick(try week(s)[1], from: nil)
        try s.saveOwnShift(OwnShift(id: "add", kind: .added, start: Dates.date("2026-11-20", "10:00"), end: Dates.date("2026-11-20", "18:00")))
        try s.add([TimeEvent(id: "t1", type: .shiftStart, at: Dates.date(mon, "06:01")), TimeEvent(id: "t2", type: .shiftEnd, at: Dates.date(mon, "14:03"))])
        let id = try s.createLogEntry()
        try s.setTitle("Übergabe", of: id)
        try Data([1, 2, 3, 0, 255]).write(to: images("a").appendingPathComponent("1-a.jpg"))
        try Data(repeating: 7, count: 200_000).write(to: images("a").appendingPathComponent("plan-x.jpg"))
        try s.addImage(to: id, file: "1-a.jpg", width: 4, height: 3)
        try s.addPlanPhoto(PlanPhoto(id: "p", weekStart: mon, file: "plan-x.jpg", width: 10, height: 5, createdAt: Date(), maskRight: 0.2, row: 0.3...0.4))
        return s
    }

    func testMoveToNewPhone() throws {
        let a = try filled(), file = dir.appendingPathComponent("x.a31")
        XCTAssertEqual(try a.bearColor(), .white)
        try a.setBearColor(.red)
        XCTAssertEqual(try a.theme(), .gray)
        try a.setTheme(.green)
        XCTAssertTrue(try a.showsMascot())
        try a.setShowsMascot(false)
        XCTAssertFalse(try a.showsPlanNames())
        try a.setShowsPlanNames(true)
        XCTAssertTrue(try a.showsTabNames())
        try a.setShowsTabNames(false)
        try a.setShowsWeather(true)
        try Backup.write(a, images: images("a"), to: file)
        let info = try Backup.inspect(file)
        XCTAssertEqual(info.name, "Max Mustermann")
        XCTAssertEqual([info.shifts, info.timeEvents, info.logEntries, info.images], [3, 2, 1, 2])

        let b = try store("b")
        let r = try Backup.restore(file, into: b, images: images("b"))
        XCTAssertEqual([r.shifts, r.timeEvents, r.logEntries, r.images], [3, 2, 1, 2])
        XCTAssertEqual(try week(b), try week(a))
        XCTAssertEqual(try b.events(), try a.events())
        XCTAssertEqual(try b.logEntries(), try a.logEntries())
        XCTAssertEqual(try b.planPhotos().map(\.row), [0.3...0.4])
        XCTAssertEqual(try b.planName(), "Max Mustermann")
        XCTAssertEqual(try b.bearColor(), .red)
        XCTAssertEqual(try b.theme(), .green)
        XCTAssertFalse(try b.showsMascot())
        XCTAssertTrue(try b.showsPlanNames())
        XCTAssertFalse(try b.showsTabNames())
        XCTAssertTrue(try b.showsWeather())
        XCTAssertEqual(try b.reminderSetting(), ReminderSetting(leadMinutes: 60, asAlarm: true, appLock: false, wakes: true, wakeLeadMinutes: 45)) // Sperre stellt jedes iPhone selbst ein
        XCTAssertEqual(try Data(contentsOf: images("b").appendingPathComponent("1-a.jpg")), Data([1, 2, 3, 0, 255]))
        // noch einmal: nichts doppelt
        XCTAssertTrue(try Backup.restore(file, into: b, images: images("b")).isEmpty)
        XCTAssertEqual(try week(b).count, 3)
    }

    func testMergeKeepsNewerAndOwnData() throws {
        let a = try filled(), file = dir.appendingPathComponent("x.a31")
        try Backup.write(a, images: images("a"), to: file)
        let id = try a.logEntries()[0].id
        Thread.sleep(forTimeInterval: 0.01)
        try a.setTitle("Neuer", of: id)
        try a.importWeek(mon, shifts: [found(mon, "09:00", "17:00")])
        try a.setName("Moritz")
        _ = try Backup.restore(file, into: a, images: images("a"))
        XCTAssertEqual(try a.logEntries()[0].title, "Neuer")
        XCTAssertEqual(Dates.time(try week(a)[0].start), "09:00")
        XCTAssertEqual(try a.planName(), "Moritz")
    }

    func testWithoutImages() throws {
        let file = dir.appendingPathComponent("x.a31")
        try Backup.write(try filled(), images: images("a"), to: file, withImages: false)
        let b = try store("b")
        XCTAssertEqual(try Backup.restore(file, into: b, images: images("b")).images, 0)
        XCTAssertEqual(try b.logEntries().count, 1)
    }

    func testBrokenFilesChangeNothing() throws {
        let file = dir.appendingPathComponent("x.a31")
        try Backup.write(try filled(), images: images("a"), to: file)
        let good = try Data(contentsOf: file)
        let b = try store("b")
        func fails(_ d: Data, _ e: BackupError, line: UInt = #line) throws {
            try d.write(to: file)
            XCTAssertThrowsError(try Backup.restore(file, into: b, images: images("b")), line: line) { XCTAssertEqual($0 as? BackupError, e, line: line) }
        }
        try fails(Data("Hallo, das ist kein Backup".utf8), .notABackup)
        try fails(Data(), .notABackup)
        try fails(good.prefix(good.count / 2), .notABackup)
        var flipped = good // ein Byte in einem Bild verändert
        flipped[good.range(of: Data(repeating: 7, count: 100))!.lowerBound + 5] = 9
        try fails(flipped, .damaged)
        XCTAssertEqual(try week(b), [])
        XCTAssertEqual(try b.logEntries(), [])
        XCTAssertNil(try b.planName())
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: images("b").path), [])
    }

    func testForeignFileCannotEscapeFolder() throws {
        for bad in ["../x.jpg", "a/b.jpg", ".hidden", "", "x\u{0}.jpg"] { XCTAssertFalse(Backup.isSafe(bad)) }
        let file = dir.appendingPathComponent("evil.a31")
        let zip = try Zip.Writer(url: file)
        let row = #"{"id":"e","entry_id":"l","position":0,"storage_key":"../evil.jpg","created_at":"2026-11-16T05:00:00.000Z"}"#
        let entry = #"{"id":"l","title":"t","created_at":"2026-11-16T05:00:00.000Z","updated_at":"2026-11-16T05:00:00.000Z"}"#
        try zip.add("daten.json", Data(#"{"format":"a31.backup","version":1,"createdAt":"x","tables":{"log_entry":[\#(entry)],"log_image":[\#(row)]}}"#.utf8))
        try zip.add("bilder/../evil.jpg", Data([1]))
        try zip.finish()
        XCTAssertEqual(try Backup.restore(file, into: try store("b"), images: images("b")).images, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("evil.jpg").path))
    }

    func testHugeNumbersDoNotCrash() throws {
        XCTAssertNil(SQLRow(values: ["n": .real(1e300)]).int("n"))
        XCTAssertNil(SQLRow(values: ["n": .real(-.infinity)]).int("n"))
        XCTAssertEqual(SQLRow(values: ["n": .real(7.9)]).int("n"), 7)
        let t = "2026-11-16T05:00:00.000Z"
        func image(_ id: String, _ width: String) -> String {
            #"{"id":"\#(id)","entry_id":"l","position":0,"storage_key":"\#(id).jpg","width":\#(width),"height":100,"created_at":"\#(t)"}"#
        }
        let file = dir.appendingPathComponent("huge.a31")
        let zip = try Zip.Writer(url: file)
        let entry = #"{"id":"l","title":"t","created_at":"\#(t)","updated_at":"\#(t)"}"#
        let images = [image("a", "1e300"), image("b", "9223372036854775807"), image("c", "100")].joined(separator: ",")
        try zip.add("daten.json", Data(#"{"format":"a31.backup","version":1,"createdAt":"x","tables":{"log_entry":[\#(entry)],"log_image":[\#(images)]}}"#.utf8))
        for id in ["a", "b", "c"] { try zip.add("bilder/\(id).jpg", Data([1])) }
        try zip.finish()
        let b = try store("b")
        XCTAssertEqual(try Backup.restore(file, into: b, images: self.images("b")).images, 1)
        XCTAssertEqual(try b.logEntries()[0].images.map(\.id), ["c"])
    }

    func testOwnRowInFrame() {
        func photo(_ row: ClosedRange<Double>?) -> PlanPhoto { PlanPhoto(id: "p", weekStart: "2026-12-28", file: "x.jpg", width: 200, height: 100, createdAt: Date(), row: row) }
        XCTAssertNil(photo(nil).rowInFrame(width: 100, height: 50))
        // passt genau
        XCTAssertEqual(photo(0.2...0.4).rowInFrame(width: 100, height: 50), 10...20)
        // Rahmen breiter: oben und unten wird je ein Viertel abgeschnitten
        XCTAssertEqual(photo(0.5...0.75).rowInFrame(width: 200, height: 50), 25...50)
        XCTAssertNil(photo(0...0.2).rowInFrame(width: 200, height: 50))
        // Rahmen höher: seitlich beschnitten, Höhe bleibt ganz
        XCTAssertEqual(photo(0.5...0.75).rowInFrame(width: 100, height: 100), 50...75)
    }

    func testOldPhotosGetAirAroundRow() throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).db").path
        do {
            let db = try Database(path: path)
            for sql in Schema.migrations.prefix(8) { try db.execute(sql) }
            try db.execute("PRAGMA user_version = 8")
            try db.execute("""
            INSERT INTO own_plan_photo VALUES ('a', '2026-12-28', 'a.jpg', 200, 100, '2026-12-28T00:00:00.000Z', 0.2, 0.4, 0.45);
            INSERT INTO own_plan_photo VALUES ('b', '2026-12-21', 'b.jpg', 200, 100, '2026-12-21T00:00:00.000Z', NULL, NULL, NULL);
            """)
        }
        let photos = try Store(path: path).planPhotos()
        XCTAssertEqual(photos.count, 2)
        XCTAssertEqual(photos[0].row?.lowerBound ?? 0, 0.39, accuracy: 1e-6)
        XCTAssertEqual(photos[0].row?.upperBound ?? 0, 0.46, accuracy: 1e-6)
        XCTAssertNil(photos[1].row)
    }

    /// Grau gilt nur für neue Nutzer. Wer die App schon hat und nie gewählt hat, behält Blau und seine Erinnerung.
    func testUpdateKeepsBlueTheme() throws {
        func old(_ sql: String) throws -> Store {
            let path = dir.appendingPathComponent("\(UUID().uuidString).db").path
            do {
                let db = try Database(path: path)
                for step in Schema.migrations.prefix(9) { try db.execute(step) }
                try db.execute("PRAGMA user_version = 9; INSERT INTO reminder_setting VALUES (1, 1, 60, 0, 0);" + sql)
            }
            return try Store(path: path)
        }
        let used = try old("INSERT INTO meta VALUES ('plan_name', 'Max');")
        XCTAssertEqual(try used.theme(), .blue)
        XCTAssertEqual(try used.bearColor(), .sky)
        XCTAssertEqual(try used.reminderSetting(), ReminderSetting(leadMinutes: 60))
        XCTAssertEqual(try old("INSERT INTO meta VALUES ('plan_name', 'Max'), ('theme', 'red');").theme(), .red)
        let fresh = try old("")
        XCTAssertEqual(try fresh.theme(), .gray)
        XCTAssertEqual(try fresh.bearColor(), .white)
    }
}
