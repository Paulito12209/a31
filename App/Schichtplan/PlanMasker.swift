import A31Core
import CoreGraphics

/// Schneidet das Plan-Foto zu und zeichnet schwarze Flächen über die Namen, bevor es gespeichert wird.
enum PlanMasker {
    /// Kleiner Überstand in Pixeln, damit keine Buchstabenreste zu sehen sind.
    private static let bleed: CGFloat = 3

    static func render(_ image: CGImage, crop: Box, masks: [Box], maxEdge: Int) -> CGImage? {
        let w = Double(image.width)
        let h = Double(image.height)
        let rect = CGRect(x: crop.x * w, y: crop.y * h, width: crop.w * w, height: crop.h * h).integral
            .intersection(CGRect(x: 0, y: 0, width: w, height: h))
        guard !rect.isEmpty, let cut = image.cropping(to: rect) else { return nil }
        let scale = min(1, Double(maxEdge) / Double(max(cut.width, cut.height)))
        let width = max(1, Int((Double(cut.width) * scale).rounded()))
        let height = max(1, Int((Double(cut.height) * scale).rounded()))
        guard let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(cut, in: CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        for m in masks {
            // CoreGraphics zählt von unten
            let r = CGRect(x: m.x * Double(width), y: (1 - m.y - m.h) * Double(height), width: m.w * Double(width), height: m.h * Double(height))
            ctx.fill(r.insetBy(dx: -bleed, dy: -bleed))
        }
        return ctx.makeImage()
    }
}
