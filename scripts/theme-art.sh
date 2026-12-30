#!/bin/bash
# Färbt Zeichnungen, Logo und App-Icon für alle Themen um, mit denselben Regeln wie die App (AppTheme.color).
# Originale sind immer die blauen Fassungen. Das Icon ohne Zusatz gehört zum Standardthema.
# Nach Änderungen an den Bildern oder Themen einmal ausführen.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
sed '/^extension Store/,$d' Core/Sources/A31Core/AppTheme.swift > "$work/AppTheme.swift"
cat > "$work/main.swift" <<'SWIFT'
import CoreGraphics
import Foundation
import ImageIO

/// Färbt ein PNG Punkt für Punkt um, Transparenz bleibt.
func recolor(_ from: URL, to: URL, _ theme: AppTheme) throws {
    guard let source = CGImageSourceCreateWithURL(from as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw CocoaError(.fileReadCorruptFile) }
    let opaque = [.none, .noneSkipLast, .noneSkipFirst].contains(image.alphaInfo)
    let info = opaque ? CGImageAlphaInfo.noneSkipLast : .premultipliedLast // Icons dürfen keine Transparenz haben
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space, bitmapInfo: info.rawValue) else { throw CocoaError(.fileReadCorruptFile) }
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let data = context.data!.bindMemory(to: UInt8.self, capacity: image.width * image.height * 4)
    var known: [UInt32: UInt32] = [:]
    for i in stride(from: 0, to: image.width * image.height * 4, by: 4) {
        let a = opaque ? 255 : UInt32(data[i + 3])
        guard a > 0 else { continue }
        let rgb = (0..<3).reduce(UInt32(0)) { $0 << 8 | min(255, (UInt32(data[i + $1]) * 255 + a / 2) / a) }
        let new = known[rgb] ?? theme.color(rgb)
        known[rgb] = new
        for c in 0..<3 { data[i + c] = UInt8(((new >> UInt32(16 - 8 * c) & 0xFF) * a + 127) / 255) }
    }
    guard let out = CGImageDestinationCreateWithURL(to as CFURL, "public.png" as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(out, context.makeImage()!, nil)
    guard CGImageDestinationFinalize(out) else { throw CocoaError(.fileWriteUnknown) }
}

/// Kopiert einen Bildsatz und färbt alle PNGs darin um.
func recolorSet(_ from: String, to: String, _ theme: AppTheme) throws {
    let source = URL(fileURLWithPath: from), target = URL(fileURLWithPath: to)
    try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
    for file in try FileManager.default.contentsOfDirectory(at: source, includingPropertiesForKeys: nil) {
        let copy = target.appendingPathComponent(file.lastPathComponent)
        if file.pathExtension == "png" {
            try recolor(file, to: copy, theme)
        } else {
            try Data(contentsOf: file).write(to: copy)
        }
    }
}

let app = "App/Ressourcen/Assets.xcassets", widget = "Widget/Assets.xcassets"
for theme in AppTheme.allCases where theme != .blue {
    let icon = theme == .standard ? "AppIcon" : "AppIcon-\(theme.rawValue)"
    try recolorSet("\(app)/AppIcon-blue.appiconset", to: "\(app)/\(icon).appiconset", theme)
    try recolorSet("\(app)/Logo.imageset", to: "\(app)/Logo-\(theme.rawValue).imageset", theme)
    try recolorSet("\(widget)/AppZeichen.imageset", to: "\(widget)/AppZeichen-\(theme.rawValue).imageset", theme)
}

let root = URL(fileURLWithPath: "App/Design/Mascot.xcassets")
for name in ["ScanPhone", "ScanCuffs", "DeckChair", "WinterQuilt"] {
    let svg = try String(contentsOf: root.appendingPathComponent("\(name).imageset/\(name).svg"), encoding: .utf8)
    let info = try String(contentsOf: root.appendingPathComponent("\(name).imageset/Contents.json"), encoding: .utf8)
    for theme in AppTheme.allCases where theme != .blue {
        var out = svg
        for match in svg.matches(of: /#([0-9A-Fa-f]{6})/) {
            let new = String(format: "#%06X", theme.color(UInt32(match.1, radix: 16)!))
            let start = svg.distance(from: svg.startIndex, to: match.range.lowerBound)
            let from = out.index(out.startIndex, offsetBy: start)
            out.replaceSubrange(from..<out.index(from, offsetBy: 7), with: new)
        }
        let id = "\(name)-\(theme.rawValue)"
        let folder = root.appendingPathComponent("Themen/\(id).imageset")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try out.write(to: folder.appendingPathComponent("\(id).svg"), atomically: true, encoding: .utf8)
        try info.replacingOccurrences(of: "\(name).svg", with: "\(id).svg").write(to: folder.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
    }
}
SWIFT
swiftc -enable-bare-slash-regex -o "$work/art" "$work/AppTheme.swift" "$work/main.swift"
"$work/art"
echo '{ "info": { "author": "xcode", "version": 1 } }' > App/Design/Mascot.xcassets/Themen/Contents.json
