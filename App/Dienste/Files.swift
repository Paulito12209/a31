import Foundation
import Security

/// Ablageorte. Sie sind dieselben wie in der früheren App, damit beim Update alles erhalten bleibt.
enum Files {
    static let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    static let images = documents.appendingPathComponent("log-images", isDirectory: true)
    private static let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("a31", isDirectory: true)

    static func database() throws -> URL {
        let folder = documents.appendingPathComponent("SQLite", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("schichtblick.db")
    }

    /// Kurzlebige Datei (Export, Import, Arbeitskopie); wird beim nächsten Start weggeräumt.
    static func temporary(_ name: String) -> URL {
        try? FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        return scratch.appendingPathComponent(name)
    }

    static func cleanTemporary() { try? FileManager.default.removeItem(at: scratch) }

    /// Die frühere App hat dort die Anmeldung des Online-Kontos abgelegt. Diese App nutzt den Schlüsselbund nicht.
    static func removeOldLogin() { SecItemDelete([kSecClass: kSecClassGenericPassword] as CFDictionary) }
}
