import A31Core
import ImageIO
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Bilder liegen nur auf diesem iPhone. Sie werden neu gezeichnet: ohne Ort, Datum und Gerät.
enum ImageStore {
    struct Saved {
        let file: String
        let width: Int
        let height: Int
    }

    static func url(_ file: String) -> URL { Files.images.appendingPathComponent(file) }

    /// Aufrechtes, verkleinertes Bild. Dekodiert gleich in der Zielgröße und spart so Speicher.
    static func decode(_ source: CGImageSource, maxEdge: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxEdge,
        ] as CFDictionary)
    }

    static func decode(_ data: Data, maxEdge: Int) -> CGImage? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap { decode($0, maxEdge: maxEdge) }
    }

    static func writeJPEG(_ image: CGImage, to url: URL, quality: Double) -> Bool {
        guard let out = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(out, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(out)
    }

    static func importLogImage(_ data: Data) -> Saved? {
        guard let image = decode(data, maxEdge: 2048) else { return nil }
        let file = "\(Int(Date().timeIntervalSince1970 * 1000))-\(UUID().uuidString.prefix(8).lowercased()).jpg"
        try? FileManager.default.createDirectory(at: Files.images, withIntermediateDirectories: true)
        guard writeJPEG(image, to: url(file), quality: 0.85) else { return nil }
        return Saved(file: file, width: image.width, height: image.height)
    }

    static func delete(_ files: [String]) {
        for f in files where !f.hasPrefix("demo:") { try? FileManager.default.removeItem(at: url(f)) }
    }

    private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.totalCostLimit = 80_000_000
        return c
    }()

    private static func key(_ file: String, _ edge: Int) -> NSString { "\(file)|\(edge)" as NSString }

    static func cached(_ file: String, edge: Int) -> UIImage? { cache.object(forKey: key(file, edge)) }

    static func load(_ file: String, edge: Int) async -> UIImage? {
        if let hit = cached(file, edge: edge) { return hit }
        return await Task.detached(priority: .userInitiated) {
            guard let source = CGImageSourceCreateWithURL(url(file) as CFURL, nil), let cg = decode(source, maxEdge: edge) else { return nil }
            let image = UIImage(cgImage: cg)
            cache.setObject(image, forKey: key(file, edge), cost: cg.bytesPerRow * cg.height)
            return image
        }.value
    }
}

/// Lokales Bild, das im Hintergrund geladen wird, damit das Scrollen nie stockt.
struct LocalImage: View {
    let file: String
    var edge = 600
    var mode: ContentMode = .fill
    @State private var image: UIImage?
    @State private var missing = false

    var body: some View {
        // Als Auflage, damit ein breites Bild den Rahmen füllt, statt das Layout auseinanderzuziehen
        Theme.soft.overlay {
            if let image = image ?? ImageStore.cached(file, edge: edge) {
                Image(uiImage: image).resizable().aspectRatio(contentMode: mode)
            } else if missing {
                Image(systemName: "photo").font(.title2).foregroundStyle(Theme.muted)
            }
        }
        .clipped()
        .contentShape(Rectangle())
        .task(id: file) {
            image = await ImageStore.load(file, edge: edge)
            missing = image == nil
        }
        .accessibilityHidden(true)
    }
}
