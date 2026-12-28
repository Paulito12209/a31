import A31Core
import Foundation
import UIKit

/// Plan-Fotos ohne Balken. Liegen getrennt von den geschwärzten Fotos: nur auf diesem iPhone, nur bei entsperrtem
/// Gerät lesbar, nie im Geräte-Backup oder in der Umzugsdatei. Gezeigt werden sie erst nach Face ID oder Code.
enum PlanOriginals {
    private static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("plan-originals", isDirectory: true)

    /// Trägt denselben Namen wie das geschwärzte Foto.
    private static func url(_ file: String) -> URL { folder.appendingPathComponent(file) }

    static func exists(_ file: String) -> Bool { FileManager.default.fileExists(atPath: url(file).path) }

    static func save(_ image: CGImage, as file: String) {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
            var f = folder
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try f.setResourceValues(values)
            guard let data = UIImage(cgImage: image).jpegData(compressionQuality: 0.7) else { return }
            try data.write(to: url(file), options: [.atomic, .completeFileProtection])
        } catch {
            try? FileManager.default.removeItem(at: url(file)) // lieber ohne als ungeschützt
        }
    }

    /// Ohne Zwischenspeicher, damit nach dem Ausblenden nichts liegen bleibt.
    static func load(_ file: String, edge: Int) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            guard let data = try? Data(contentsOf: url(file)) else { return nil }
            return ImageStore.decode(data, maxEdge: edge).map { UIImage(cgImage: $0) }
        }.value
    }

    /// Löscht alles, wozu es kein Foto mehr gibt: nach dem Löschen, Zurücksetzen oder einem Umzug.
    static func prune(keeping photos: [PlanPhoto]) {
        let keep = Set(photos.map(\.file))
        for f in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where !keep.contains(f) {
            try? FileManager.default.removeItem(at: url(f))
        }
    }
}
