import PDFKit
import UIKit

/// Plan aus der Dateien-App: ein Bild, oder ein PDF, dessen Seiten als Bilder gelesen werden.
enum PlanFile {
    static func images(_ url: URL) -> [Data] {
        // Außerhalb der App liegende Dateien darf sie nur so lange lesen
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return [] }
        guard let pdf = PDFDocument(data: data) else { return [data] }
        return (0..<min(pdf.pageCount, 4)).compactMap { pdf.page(at: $0).flatMap(render) }
    }

    private static func render(_ page: PDFPage) -> Data? {
        let box = page.bounds(for: .cropBox).size
        let turned = page.rotation % 180 != 0
        let size = turned ? CGSize(width: box.height, height: box.width) : box
        guard max(size.width, size.height) > 0 else { return nil }
        let scale = 3000 / max(size.width, size.height) // so groß, wie der Leser Fotos nutzt
        return page.thumbnail(of: CGSize(width: size.width * scale, height: size.height * scale), for: .cropBox).jpegData(compressionQuality: 0.92)
    }
}
