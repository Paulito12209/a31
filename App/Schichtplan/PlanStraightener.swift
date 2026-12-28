import A31Core
import CoreImage

/// Entzerrt ein schief oder schräg fotografiertes Blatt, damit Zeilen waagerecht liegen und die Markierung genau passt.
enum PlanStraightener {
    /// `nil`, wenn das Foto schon gerade ist oder sich die Lage nicht sicher bestimmen lässt.
    /// Zuerst nach den Linien der Tabelle, ohne sichtbare Linien nach den Textzeilen.
    static func straighten(_ image: CGImage) -> CGImage? {
        flatten(image) ?? turn(image)
    }

    private static func flatten(_ image: CGImage) -> CGImage? {
        let scale = min(1, 1600 / Double(max(image.width, image.height)))
        let w = Int(Double(image.width) * scale), h = Int(Double(image.height) * scale)
        var gray = [UInt8](repeating: 0, count: w * h)
        let drawn = gray.withUnsafeMutableBytes { buffer -> Bool in
            guard let c = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            c.interpolationQuality = .high
            c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn, let corners = Rectify.corners(gray: gray, width: w, height: h) else { return nil }
        // Zurück in voller Größe, aber höchstens 3600 Pixel; Core Image zählt von unten
        let wide = corners.map(\.x).max()!, high = corners.map(\.y).max()!
        let zoom = min(1 / scale, 3600 / max(wide, high))
        let p = corners.map { CIVector(x: $0.x * zoom, y: (high - $0.y) * zoom) }
        let flat = CIImage(cgImage: image).applyingFilter("CIPerspectiveTransform", parameters: [
            "inputTopLeft": p[0], "inputTopRight": p[1], "inputBottomRight": p[2], "inputBottomLeft": p[3],
        ])
        return render(flat)
    }

    private static func render(_ image: CIImage) -> CGImage? {
        let extent = image.extent.integral
        let flat = image.composited(over: CIImage(color: .white).cropped(to: extent))
        return CIContext(options: [.cacheIntermediates: false]).createCGImage(flat, from: extent)
    }

    private static func turn(_ image: CGImage) -> CGImage? {
        guard let found = try? LineReader.observe(image) else { return nil }
        let w = Double(image.width), h = Double(image.height)
        // Vision zählt von unten, der Winkel hier von oben
        let lines = found.map { o in
            (dx: Double(o.bottomRight.x - o.bottomLeft.x) * w, dy: Double(o.bottomLeft.y - o.bottomRight.y) * h)
        }
        guard let angle = Skew.angle(baselines: lines) else { return nil }
        return render(CIImage(cgImage: image).transformed(by: CGAffineTransform(rotationAngle: angle), highQualityDownsample: true))
    }
}
