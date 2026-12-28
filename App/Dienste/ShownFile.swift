import Foundation

/// Merkt sich, was zuletzt in der Dynamic Island stand. Gilt nur bis zum nächsten Update der App,
/// denn dabei beendet iOS laufende Anzeigen, und sie dürfen wiederkommen.
struct ShownFile<Value: Codable> {
    private struct Content: Codable {
        /// Ändert sich mit jedem Update
        var install = Bundle.main.bundlePath
        var value: Value
    }

    private let url: URL

    init(_ name: String) { url = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(name) }

    func load() -> Value? {
        guard let data = try? Data(contentsOf: url), let content = try? JSONDecoder().decode(Content.self, from: data) else { return nil }
        return content.install == Bundle.main.bundlePath ? content.value : nil
    }

    func save(_ value: Value) { try? JSONEncoder().encode(Content(value: value)).write(to: url, options: .atomic) }
    func delete() { try? FileManager.default.removeItem(at: url) }
}
