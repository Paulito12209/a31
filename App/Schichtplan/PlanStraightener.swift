import A31Core
import CoreImage
import Vision

/// Entzerrt ein schief oder schräg fotografiertes Blatt, damit Zeilen waagerecht liegen und die Markierung genau passt.
enum PlanStraightener {
    /// `nil`, wenn das Foto schon gerade ist oder sich die Lage nicht sicher bestimmen lässt.
    /// Zuerst nach den Linien der Tabelle, ohne sichtbare Linien nach den Textzeilen.
    static func straighten(_ image: CGImage) -> CGImage? {
        flatten(image) ?? turn(image)
    }

    /// Nur das Blatt, ohne Wand oder Tisch drumherum und von vorn gesehen. So ist die Schrift beim Lesen größer.
    /// `nil`, wenn kein Blatt zu finden ist oder es zu klein wäre.
    static func sheet(_ image: CGImage) -> CGImage? {
        let request = VNDetectDocumentSegmentationRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        guard let found = request.results?.first, found.boundingBox.width * found.boundingBox.height > 0.15 else { return nil }
        let w = Double(image.width), h = Double(image.height)
        func corner(_ p: CGPoint) -> CIVector { CIVector(x: p.x * w, y: p.y * h) }
        return render(CIImage(cgImage: image).applyingFilter("CIPerspectiveCorrection", parameters: [
            "inputTopLeft": corner(found.topLeft), "inputTopRight": corner(found.topRight),
            "inputBottomLeft": corner(found.bottomLeft), "inputBottomRight": corner(found.bottomRight),
        ]))
    }

    /// Dasselbe Bild mit hellem Papier und dunkler Schrift. Hilft bei Schatten und blassem Druck.
    static func enhance(_ image: CGImage) -> CGImage? {
        render(CIImage(cgImage: image).applyingFilter("CIDocumentEnhancer", parameters: ["inputAmount": 1]))
    }

    /// So verwischt, dass Ziffern leicht verwechselt oder übersehen werden.
    /// `table` ist verlässlicher: Das vermeintliche Blatt enthält manchmal noch Wand oder Tisch, deren Muster scharf wirkt.
    /// Im engeren Ausschnitt ist die Schrift größer und weicher, deshalb zwei Grenzwerte (an Testfotos geeicht).
    static func isBlurry(table: CGImage?, sheet: CGImage?) -> Bool {
        if let table, let detail = detail(table) { return detail < 0.58 }
        return (sheet.flatMap(detail) ?? 1) < 0.65
    }

    /// Ausschnitt in Anteilen des Bildes, von oben links gezählt
    static func cut(_ image: CGImage, to box: Box) -> CGImage? {
        let w = Double(image.width), h = Double(image.height)
        return image.cropping(to: CGRect(x: box.x * w, y: box.y * h, width: box.w * w, height: box.h * h))
    }

    /// Immer bei gleicher Breite gemessen, damit ein Grenzwert für alle Fotos passt.
    static func detail(_ image: CGImage) -> Double? {
        let w = 2800, h = image.height * w / max(1, image.width)
        return gray(image, width: w, height: h).flatMap { Sharpness.detail(gray: $0, width: w, height: h) }
    }

    private static func gray(_ image: CGImage, width w: Int, height h: Int) -> [UInt8]? {
        var gray = [UInt8](repeating: 0, count: w * h)
        let drawn = gray.withUnsafeMutableBytes { buffer -> Bool in
            guard let c = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            c.interpolationQuality = .high
            c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return drawn ? gray : nil
    }

    private static func flatten(_ image: CGImage) -> CGImage? {
        let scale = min(1, 1600 / Double(max(image.width, image.height)))
        let w = Int(Double(image.width) * scale), h = Int(Double(image.height) * scale)
        guard let gray = gray(image, width: w, height: h), let corners = Rectify.corners(gray: gray, width: w, height: h) else { return nil }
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

    /// Quer oder kopfüber aufgenommen: so gedreht, dass die Schrift aufrecht steht. `nil`, wenn sie das schon tut.
    static func upright(_ image: CGImage) -> CGImage? {
        guard let found = try? LineReader.observe(image) else { return nil }
        let turns = Skew.quarterTurns(baselines: baselines(found, image))
        guard turns > 0 else { return nil }
        return render(CIImage(cgImage: image).oriented([.right, .down, .left][turns - 1]))
    }

    /// Vision zählt von unten, die Winkel hier von oben
    private static func baselines(_ found: [VNRecognizedTextObservation], _ image: CGImage) -> [(dx: Double, dy: Double)] {
        let w = Double(image.width), h = Double(image.height)
        return found.map { (dx: Double($0.bottomRight.x - $0.bottomLeft.x) * w, dy: Double($0.bottomLeft.y - $0.bottomRight.y) * h) }
    }

    private static func turn(_ image: CGImage) -> CGImage? {
        guard let found = try? LineReader.observe(image) else { return nil }
        guard let angle = Skew.angle(baselines: baselines(found, image)) else { return nil }
        return render(CIImage(cgImage: image).transformed(by: CGAffineTransform(rotationAngle: angle), highQualityDownsample: true))
    }
}
