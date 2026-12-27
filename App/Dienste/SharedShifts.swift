import A31Core
import Foundation
import WidgetKit

/// Übergabe an das Widget: eine kleine Datei im gemeinsamen Ordner auf diesem iPhone, nur mit Beginn und Ende.
/// Die Datenbank bleibt in der App. Diese Datei gehört zu App und Widget.
enum SharedShifts {
    private static var file: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.app.a31.pilot")?.appendingPathComponent("schichten.json")
    }

    /// `nil`, solange die App noch nichts bereitgelegt hat.
    static func load() -> [ShiftTime]? {
        guard let file, let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode([ShiftTime].self, from: data)
    }

    static func save(_ shifts: [ShiftTime]) {
        guard let file, load() != shifts, let data = try? JSONEncoder().encode(shifts) else { return }
        // Auch bei gesperrtem iPhone lesbar, damit das Widget weiterschalten kann
        guard (try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil else { return }
        WidgetCenter.shared.reloadAllTimelines()
    }
}
