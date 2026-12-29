import A31Core
import CoreImage
import UIKit
import Vision

/// Liest ein Plan-Foto auf dem iPhone. Nichts davon wird gespeichert, protokolliert oder gesendet.
///
/// - ab iOS 26 zuerst die Tabellenerkennung von Apple,
/// - sonst (und wenn die kein Raster findet) einzelne Textzeilen mit ihrer Lage. Aus denen
///   baut `GfosPlan` die Tabelle nach. So funktioniert das Scannen ab iOS 18.
enum PlanReader {
    struct Scan {
        let sheet: GfosPlan.Sheet
        /// Für Zuschnitt und Schwärzung; `nil`, wenn die Namen nicht sicher verdeckt werden könnten
        let layout: PlanPhotoLayout?
    }

    static func scan(_ image: CGImage, today: DayKey) async throws -> Result<Scan, GfosPlan.ReadError> {
        let source = CIImage(cgImage: image)
        var failure = GfosPlan.ReadError(.notAPlan)
        if #available(iOS 26.0, *), let tables = try? await TableReader.read(source) {
            switch evaluate(tables, today: today) {
            case .success(let scan): return .success(scan)
            case .failure(let e): failure = e
            }
        }
        try Task.checkCancellation()
        for lines in try await LineReader.read(source) {
            switch evaluate(lines, today: today) {
            case .success(let scan): return .success(scan)
            case .failure(let e): if e.failure != .notAPlan { failure = e }
            }
        }
        return .failure(failure)
    }

    /// Ein gelesenes Blatt. Namen bleiben nur hier im Arbeitsspeicher.
    struct Page {
        let image: CGImage
        let scan: Scan
    }

    /// Erst gerade gedreht; klappt das Lesen dann nicht, noch einmal wie fotografiert. `nil`: kein Bild oder abgebrochen.
    static func open(_ data: Data, today: DayKey) async -> Result<Page, GfosPlan.ReadError>? {
        guard let photo = await Task.detached(operation: { ImageStore.decode(data, maxEdge: 3000) }).value else { return nil }
        let straight = await Task.detached { PlanStraightener.straighten(photo) }.value
        var last: Result<Page, GfosPlan.ReadError>?
        for candidate in [straight, photo].compactMap({ $0 }) {
            if Task.isCancelled { return nil }
            guard let reading = try? await scan(candidate, today: today) else { continue }
            last = reading.map { Page(image: candidate, scan: $0) }
            if case .success = reading { break }
        }
        return Task.isCancelled ? nil : last
    }

    enum Cover {
        case noPlan
        /// Plan mit verdeckten Namen, nur der eigene ist zu sehen
        case covered(Data)
        /// Namen sind wahrscheinlich im Bild, lassen sich aber nicht sicher verdecken
        case unsafe
    }

    /// Verdeckt die Namen, falls das Bild ein Plan ist.
    static func cover(_ data: Data, name: String, today: DayKey) async -> Cover {
        switch await open(data, today: today) {
        case .success(let page):
            guard let layout = page.scan.layout else { return .unsafe }
            var row: Int?
            if case .one(let p) = page.scan.sheet.match(name: name) { row = p.row }
            guard let image = PlanMasker.render(page.image, crop: layout.crop, masks: layout.masks(showing: row), maxEdge: 2048),
                  let jpeg = UIImage(cgImage: image).jpegData(compressionQuality: 0.9) else { return .unsafe }
            return .covered(jpeg)
        case .failure(let e) where e.failure != .notAPlan:
            return .unsafe
        default:
            let names = await Task.detached { () -> Bool in
                guard let photo = ImageStore.decode(data, maxEdge: 3000), let found = try? LineReader.observe(photo) else { return false }
                return PlanText.looksLikeNameList(found.compactMap { $0.topCandidates(1).first?.string })
            }.value
            return names ? .unsafe : .noPlan
        }
    }

    private static func evaluate(_ result: ReaderResult, today: DayKey) -> Result<Scan, GfosPlan.ReadError> {
        GfosPlan.open(result, today: today).map { Scan(sheet: $0, layout: PlanPhotoLayout.analyze(result, today: today)) }
    }
}

/// Ein Erkennungsversuch: Ausschnitt, Vergrößerung, Graustufen. Der Kontrast bleibt moderat,
/// damit aus einer 6 keine 8 wird. Es ist immer nur ein Bild im Speicher.
struct ReadPass {
    var crop = false
    var zoom = false
    var gray = false

    func render(_ source: CIImage, rect: CGRect, context: CIContext) -> CGImage? {
        let extent = source.extent
        var image = source.cropped(to: rect)
        if !extent.contains(rect) {
            image = source.composited(over: CIImage(color: .white).cropped(to: rect))
        }
        image = image.transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
        if zoom {
            // Obergrenze, damit das Vergrößern die Schrift nicht verwischt
            let scale = min(crop ? 2.5 : 4, 3200 / max(rect.width, rect.height))
            guard scale >= 1.1 else { return nil }
            image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale), highQualityDownsample: true)
        }
        if gray {
            image = image.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0, kCIInputContrastKey: 1.15])
        }
        return context.createCGImage(image, from: image.extent)
    }
}

/// Einfache Texterkennung, verfügbar auf allen unterstützten iPhones.
enum LineReader {
    /// Ergebnisse, das vielversprechendste zuerst.
    static func read(_ source: CIImage) async throws -> [ReaderResult] {
        try await Task.detached(priority: .userInitiated) {
            let context = CIContext(options: [.cacheIntermediates: false])
            var found: [(PlanCoverage, ReaderResult)] = []
            for pass in [ReadPass(), ReadPass(zoom: true, gray: true), ReadPass(gray: true)] {
                try Task.checkCancellation()
                guard let image = pass.render(source, rect: source.extent, context: context) else { continue }
                let lines = try recognize(image)
                let coverage = PlanCoverage(lines.map { [$0.text] })
                found.append((coverage, ReaderResult(tables: [], lines: lines, fullText: lines.map(\.text).joined(separator: "\n"))))
            }
            return found.sorted { $0.0.isBetter(than: $1.0) }.map(\.1)
        }.value
    }

    static func observe(_ image: CGImage) throws -> [VNRecognizedTextObservation] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["de-DE"]
        request.usesLanguageCorrection = false // sonst werden aus Uhrzeiten und Namen „richtige“ Wörter
        try VNImageRequestHandler(cgImage: image).perform([request])
        return request.results ?? []
    }

    private static func recognize(_ image: CGImage) throws -> [ReaderLine] {
        var out: [ReaderLine] = []
        for line in try observe(image) {
            guard let text = line.topCandidates(1).first else { continue }
            // Mehrere Spalten in einer Zeile: jedes Stück bekommt seine eigene Lage
            for piece in PlanText.pieces(of: text.string) {
                let box = (try? text.boundingBox(for: piece))?.boundingBox ?? line.boundingBox
                out.append(ReaderLine(text: String(text.string[piece]), box: Box(x: box.minX, y: 1 - box.maxY, w: box.width, h: box.height)))
            }
        }
        return out
    }
}

/// Tabellenerkennung ab iOS 26.
@available(iOS 26.0, *)
enum TableReader {
    static func read(_ source: CIImage) async throws -> ReaderResult {
        let passes = [
            ReadPass(), ReadPass(zoom: true, gray: true), ReadPass(gray: true),
            ReadPass(crop: true, zoom: true, gray: true), ReadPass(crop: true, gray: true), ReadPass(crop: true),
        ]
        let context = CIContext(options: [.cacheIntermediates: false])
        let request = RecognizeDocumentsRequest()
        let extent = source.extent
        var bounds: CGRect?
        var tight = false
        var originalText = ""
        var lines: [ReaderLine] = []
        var lineCoverage = PlanCoverage([])
        var best: ReaderResult?
        var bestCoverage = PlanCoverage([])

        for (i, pass) in passes.enumerated() {
            try Task.checkCancellation()
            if i == 2, bestCoverage.isComplete(visibleTimes: lineCoverage.times) { break }
            guard var rect = pass.crop ? bounds : extent else { continue }
            if i == 1, tight {
                // Etwas Weißraum verhindert, dass randnahe Zeilen abgeschnitten werden
                let margin = (max(extent.width, extent.height) * 0.03).rounded()
                rect = extent.insetBy(dx: -margin, dy: -margin)
            }
            guard let image = pass.render(source, rect: rect, context: context) else { continue }
            let found: [DocumentObservation]
            do {
                found = try await request.perform(on: image)
            } catch {
                if i == 0 { throw error }
                continue
            }
            let text = found.map { $0.document.text.transcript }.joined(separator: "\n")
            if i == 0 { originalText = text }
            if !pass.crop {
                let read = found.flatMap { $0.document.text.lines }
                if i == 0 {
                    let boxes = read.map { $0.boundingBox.cgRect }
                    bounds = PlanCoverage.textBounds(boxes, in: extent)
                    let interior = CGRect(x: 0.03, y: 0.03, width: 0.94, height: 0.94)
                    tight = boxes.contains { !$0.isEmpty && !interior.contains($0) }
                }
                let current = read.compactMap { line in
                    line.topCandidates(1).first.map { ReaderLine(text: $0.string, box: PlanCoverage.originalBox(line.boundingBox.cgRect, crop: rect, extent: extent)) }
                }
                let coverage = PlanCoverage(current.map { [$0.text] })
                if coverage.isBetter(than: lineCoverage) {
                    lines = current
                    lineCoverage = coverage
                }
            }
            let tables = found.flatMap { $0.document.tables }
            var top = PlanCoverage([])
            for t in tables {
                let c = PlanCoverage(t.rows.map { $0.map { $0.content.text.transcript } })
                if c.usable, c.isBetter(than: top) { top = c }
            }
            guard top.usable, top.isBetter(than: bestCoverage) else { continue }
            bestCoverage = top
            best = ReaderResult(
                tables: tables.map { t in
                    ReaderTable(cells: t.rows.flatMap { row in
                        row.map { cell in
                            ReaderCell(
                                text: cell.content.text.transcript,
                                row: cell.rowRange.lowerBound, rowSpan: cell.rowRange.count,
                                col: cell.columnRange.lowerBound, colSpan: cell.columnRange.count,
                                box: PlanCoverage.originalBox(cell.content.boundingRegion.boundingBox.cgRect, crop: rect, extent: extent)
                            )
                        }
                    })
                },
                fullText: pass.crop ? originalText + "\n" + text : text
            )
            if top.isComplete(visibleTimes: lineCoverage.times), !(i == 0 && tight) { break }
        }
        var result = best ?? ReaderResult(tables: [], fullText: originalText)
        result.lines = lines
        return result
    }
}
