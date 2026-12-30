import A31Core
import Foundation
import WidgetKit

/// Übergabe an das Widget: eine kleine Datei im gemeinsamen Ordner auf diesem iPhone, nur mit Beginn und Ende.
/// Die Datenbank bleibt in der App. Diese Datei gehört zu App und Widget.
enum SharedShifts {
    private static var file: URL? { shared("schichten.json") }

    fileprivate static func shared(_ name: String) -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.app.a31.pilot")?.appendingPathComponent(name)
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

/// Farbthema für Widget und Dynamic Island, liegt im selben Ordner.
enum SharedTheme {
    private static var file: URL? { SharedShifts.shared("thema.txt") }

    /// Im Widget vor dem Zeichnen: Thema der App übernehmen.
    static func apply() { Theme.current = load() }

    private static func load() -> AppTheme {
        file.flatMap { try? String(contentsOf: $0, encoding: .utf8) }.flatMap(AppTheme.init(rawValue:)) ?? .blue
    }

    static func save(_ theme: AppTheme) {
        guard let file, load() != theme else { return }
        guard (try? Data(theme.rawValue.utf8).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil else { return }
        WidgetCenter.shared.reloadAllTimelines()
    }
}
