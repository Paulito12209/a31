import A31Core
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Der Zustand der App. Alles kommt aus der lokalen Datenbank; nach jeder Änderung wird neu geladen.
@MainActor
@Observable
final class AppModel {
    @ObservationIgnored let store: Store?

    private(set) var name: String?
    private(set) var shifts: [Shift] = []
    private(set) var events: [TimeEvent] = []
    private(set) var tracking = TrackingState()
    private(set) var entries: [LogSummary] = []
    private(set) var photos: [PlanPhoto] = [] {
        didSet { if photos != oldValue { PlanOriginals.prune(keeping: photos) } }
    }
    private(set) var templates: [ShiftTemplate] = []
    private(set) var bearColor = BearColor.standard
    private(set) var showsMascot = true
    /// Farbe des Bären, `nil`: ausgeblendet
    var mascot: BearColor? { showsMascot ? bearColor : nil }
    private(set) var reminder = ReminderSetting()
    /// Vor jeder Schicht klingelt ein Wecker
    var wakes: Bool { reminder.wakes && AlarmCenter.isSupported }
    /// Zuletzt am Auge gewählt: Namen der Kollegen zeigen
    private(set) var showsPlanNames = false
    /// Namen unter den Zeichen der Leiste
    private(set) var showsTabNames = true
    /// Wetter auf der Startseite, siehe `WeatherCenter`
    private(set) var showsWeather = false
    private(set) var weather: HomeWeather?
    /// Der letzte Versuch hat nicht geklappt
    private(set) var weatherFailed = false
    @ObservationIgnored private var weatherTried: Date?
    private(set) var logDays: Set<DayKey> = []
    private(set) var shiftsByDay: [DayKey: [Shift]] = [:]
    private(set) var today = Dates.dayKey(Date())

    var problem: String?
    var incoming: SharedFile?
    /// Geteilte Bilder: fragen, ob Plan oder Logbuch
    var sharedImages: SharedImages?
    /// Knopf aus der Dynamic Island: diese Rückfrage zeigen
    var asking: TrackingAction?
    /// Die Farbauswahl ist offen, das App-Icon wartet so lange
    var choosingTheme = false

    /// So weit reichen Wochenleiste und geladene Schichten.
    static let reach = 182

    init() {
        do {
            let store = try Store(path: Files.database().path)
            if try store.adoptPreviousApp() { Files.removeOldLogin() }
            self.store = store
        } catch {
            store = nil
        }
        refresh()
        Files.cleanTemporary()
    }

    // MARK: Laden und Ändern

    func refresh() {
        guard let store else { return }
        do {
            today = Dates.dayKey(Date())
            name = try store.planName()
            shifts = try store.shifts(from: Dates.startOfDay(Dates.addDays(today, -Self.reach - 7)), to: Dates.startOfDay(Dates.addDays(today, Self.reach + 8)))
            shiftsByDay = Dictionary(grouping: shifts) { Dates.dayKey($0.start) }
            events = try store.events()
            tracking = TrackingState(events: events)
            entries = try store.logEntries()
            logDays = Set(entries.filter { !$0.isEmpty }.map { Dates.dayKey($0.createdAt) })
            photos = try store.planPhotos()
            templates = try store.templates()
            bearColor = try store.bearColor()
            showsMascot = try store.showsMascot()
            show(try store.theme())
            reminder = try store.reminderSetting()
            showsPlanNames = try store.showsPlanNames()
            showsTabNames = try store.showsTabNames()
            showsWeather = try store.showsWeather()
            weather = showsWeather ? try store.weather().flatMap { $0.isUsable(Date()) ? $0 : nil } : nil
            if !showsWeather { SharedWeather.save(nil) }
            ReminderCenter.shared.reconcile(shifts: shifts, setting: reminder)
            AlarmCenter.shared.reconcile(shifts: shifts, setting: reminder)
            let upcoming = NextShift.upcoming(shifts, now: Date())
            SharedShifts.save(upcoming)
            CountdownCenter.shared.sync(upcoming, tracking: tracking.status != .free)
            TrackingCenter.shared.sync(tracking, plannedEnd: currentShift(at: Date())?.end)
        } catch {
            problem = "Deine Daten konnten nicht geladen werden."
        }
    }

    /// Ändert etwas in der Datenbank und lädt neu. Gibt `nil` zurück, wenn es nicht geklappt hat.
    @discardableResult
    func change<T>(_ body: (Store) throws -> T) -> T? {
        guard let store else { return nil }
        do {
            let result = try body(store)
            refresh()
            return result
        } catch {
            problem = "Das konnte nicht gespeichert werden. Bitte prüfe, ob auf dem iPhone noch Speicher frei ist."
            return nil
        }
    }

    private func show(_ theme: AppTheme) {
        SharedTheme.save(theme)
        guard Theme.current != theme else { return }
        Theme.current = theme
        Theme.applyNavigationFonts()
    }

    // MARK: Wetter

    func setShowsWeather(_ on: Bool) {
        weatherTried = nil
        weatherFailed = false
        change { try $0.setShowsWeather(on) }
    }

    /// Höchstens einmal pro Stunde, nach einem Fehler frühestens nach fünf Minuten wieder.
    func updateWeather() async {
        let now = Date()
        if weather?.isUsable(now) == false { weather = nil }
        // Fehlt dem Widget die Vorhersage, etwa nach einem Update, gleich laden
        guard showsWeather, weather?.isFresh(now) != true || SharedWeather.load().isEmpty else { return }
        if let weatherTried, (0..<300).contains(now.timeIntervalSince(weatherTried)) { return }
        // Gefragt wird nur in den Einstellungen, nie überraschend auf der Startseite
        guard WeatherCenter.shared.isAllowed else { return }
        weatherTried = now
        do {
            let new = try await WeatherCenter.shared.load()
            // Inzwischen ausgeschaltet oder alles gelöscht
            guard showsWeather, let now = new.first else { return }
            change { try $0.setWeather(now) }
            SharedWeather.save(new)
            weatherFailed = false
        } catch {
            weatherFailed = showsWeather
        }
    }

    // MARK: Schichten

    /// Die Schicht, um die es an einem Tag geht: erst eine, die gilt, sonst die gestrichene.
    func shift(on day: DayKey) -> Shift? {
        let list = shiftsByDay[day] ?? []
        return list.first { !$0.isCancelled } ?? list.first
    }

    func nextShift(after now: Date) -> Shift? { shifts.first { !$0.isCancelled && $0.start > now } }

    func currentShift(at now: Date) -> Shift? {
        shifts.filter { !$0.isCancelled && $0.end > now && $0.start < now.addingTimeInterval(4 * Dates.hour) }.first
    }

    // MARK: Zeiten

    func track(_ action: TrackingAction, sick: Bool = false) {
        guard let types = TrackingState.events(for: action, in: tracking.status) else { return }
        let now = Date()
        let current = currentShift(at: now)
        change { store in
            try store.add(types.map { TimeEvent(id: Store.newId(), type: $0, at: now, shiftId: current?.id) })
            if sick, let current { try store.markSick(current, from: now) }
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    /// Knopf in der Dynamic Island oder auf dem Sperrbildschirm: nur nachfragen, nie direkt stempeln.
    func ask(_ action: TrackingAction) {
        refresh()
        guard name != nil, TrackingState.allowed(tracking.status).contains(action) else { return }
        asking = nil
        // Ein offenes Blatt würde die Rückfrage verdecken
        closeSheets { self.asking = action }
    }

    // MARK: Bilder

    func addImages(_ data: [Data], to entryId: String) async {
        var failed = 0
        for d in data {
            guard let saved = await Task.detached(operation: { ImageStore.importLogImage(d) }).value else {
                failed += 1
                continue
            }
            // Eintrag inzwischen gelöscht: Bild wieder wegräumen, ohne Fehlermeldung
            guard (try? store?.logEntry(entryId)) != nil else { return ImageStore.delete([saved.file]) }
            if change({ try $0.addImage(to: entryId, file: saved.file, width: saved.width, height: saved.height) }) == nil { ImageStore.delete([saved.file]) }
        }
        if failed > 0 { problem = failed == 1 ? "Ein Bild konnte nicht gelesen werden." : "\(failed) Bilder konnten nicht gelesen werden." }
    }

    /// Aus der Mediathek gewählte Bilder an einen Eintrag hängen.
    func addImages(_ items: [PhotosPickerItem], to entryId: String) async {
        var data: [Data] = []
        for i in items { if let d = try? await i.loadTransferable(type: Data.self) { data.append(d) } }
        if data.count < items.count { problem = "Nicht alle Bilder konnten geladen werden. Liegen sie in iCloud, brauchst du kurz Internet." }
        await addImages(data, to: entryId)
    }

    func deleteImage(_ image: LogImage) {
        if let file = change({ try $0.deleteImage(image.id) }) ?? nil { ImageStore.delete([file]) }
    }

    func deleteEntry(_ id: String) {
        if let files = change({ try $0.deleteLogEntry(id) }) { ImageStore.delete(files) }
    }

    func deletePhoto(_ photo: PlanPhoto) {
        if change({ try $0.deletePlanPhoto(photo.id) }) != nil { ImageStore.delete([photo.file]) }
    }

    func eraseAll() {
        guard let files = change({ try $0.eraseAll() }) else { return }
        ImageStore.delete(files)
        ReminderCenter.shared.cancelAll()
        AlarmCenter.shared.cancelAll()
        LockWindow.shared.unlock()
    }

    // MARK: Umzugsdatei

    /// Datei aus WhatsApp, AirDrop oder „Dateien“ annehmen: erst kopieren, dann nachfragen.
    func receive(_ url: URL) {
        guard url.isFileURL, store != nil else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true { return receiveImage(url) }
        let copy = Files.temporary("import-\(UUID().uuidString).a31")
        do {
            try FileManager.default.copyItem(at: url, to: copy)
        } catch {
            problem = "Die Datei konnte nicht geöffnet werden. Liegt sie in iCloud, lade sie zuerst auf dieses iPhone."
            return
        }
        // Von iOS in „Inbox“ abgelegte Kopien nicht liegen lassen
        if url.deletingLastPathComponent().lastPathComponent == "Inbox" { try? FileManager.default.removeItem(at: url) }
        // Ein offenes Blatt würde den Import verdecken
        closeSheets { self.incoming = SharedFile(url: copy) }
    }

    /// Bild aus dem Teilen-Menü. Mehrere kommen einzeln an und landen in derselben Auswahl.
    private func receiveImage(_ url: URL) {
        // Die Kopie von iOS zeigt womöglich Namen, deshalb in jedem Fall wegräumen
        defer { if url.deletingLastPathComponent().lastPathComponent == "Inbox" { try? FileManager.default.removeItem(at: url) } }
        guard name != nil else {
            problem = "Richte A31 zuerst ein. Danach kannst du das Bild noch einmal teilen."
            return
        }
        let copy = Files.temporary("bild-\(UUID().uuidString).\(url.pathExtension)")
        do {
            try Data(contentsOf: url).write(to: copy, options: .completeFileProtection)
        } catch {
            problem = "Das Bild konnte nicht geöffnet werden. Liegt es in iCloud, lade es zuerst auf dieses iPhone."
            return
        }
        let show: () -> Void = {
            if self.sharedImages == nil { self.sharedImages = SharedImages(urls: [copy]) } else { self.sharedImages?.urls.append(copy) }
        }
        if sharedImages == nil { closeSheets(then: show) } else { show() }
    }

    private func closeSheets(then done: @escaping () -> Void) {
        let root = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first { !($0 is LockWindow.Window) } }.first?.rootViewController
        if let root, root.presentedViewController != nil {
            root.dismiss(animated: true, completion: done)
        } else {
            done()
        }
    }

    // MARK: Erscheinungsbild

    enum Appearance: String, CaseIterable, Identifiable {
        case light, system, dark
        var id: String { rawValue }
        var label: String { self == .system ? "Automatisch" : self == .light ? "Hell" : "Dunkel" }
        var style: UIUserInterfaceStyle { self == .system ? .unspecified : self == .light ? .light : .dark }
    }

    /// Liegt wie in der früheren App in dieser Datei, damit die Wahl erhalten bleibt.
    private static let appearanceFile = Files.documents.appendingPathComponent("appearance.txt")
    var appearance: Appearance = (try? String(contentsOf: appearanceFile, encoding: .utf8))
        .flatMap { Appearance(rawValue: $0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? .system {
        didSet {
            try? appearance.rawValue.write(to: Self.appearanceFile, atomically: true, encoding: .utf8)
            applyAppearance()
        }
    }

    func applyAppearance() {
        for scene in UIApplication.shared.connectedScenes {
            for window in (scene as? UIWindowScene)?.windows ?? [] { window.overrideUserInterfaceStyle = appearance.style }
        }
    }
}
