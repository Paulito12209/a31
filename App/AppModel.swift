import A31Core
import SwiftUI
import UIKit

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
    private(set) var bearColor = BearColor.sky
    private(set) var reminder = ReminderSetting()
    private(set) var logDays: Set<DayKey> = []
    private(set) var shiftsByDay: [DayKey: [Shift]] = [:]
    private(set) var today = Dates.dayKey(Date())

    var problem: String?
    var incoming: SharedFile?
    /// Knopf aus der Dynamic Island: diese Rückfrage zeigen
    var asking: TrackingAction?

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
            reminder = try store.reminderSetting()
            ReminderCenter.shared.reconcile(shifts: shifts, setting: reminder)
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
            change { try $0.addImage(to: entryId, file: saved.file, width: saved.width, height: saved.height) }
        }
        if failed > 0 { problem = failed == 1 ? "Ein Bild konnte nicht gelesen werden." : "\(failed) Bilder konnten nicht gelesen werden." }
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
        LockWindow.shared.unlock()
    }

    // MARK: Umzugsdatei

    /// Datei aus WhatsApp, AirDrop oder „Dateien“ annehmen: erst kopieren, dann nachfragen.
    func receive(_ url: URL) {
        guard url.isFileURL, store != nil else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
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
        case system, light, dark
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
