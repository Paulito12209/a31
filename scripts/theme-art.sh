#!/bin/bash
# Färbt die Zeichnungen für alle Themen um, mit denselben Regeln wie die App (AppTheme.color).
# Nach Änderungen an den Bildern oder Themen einmal ausführen.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
sed '/^extension Store/,$d' Core/Sources/A31Core/AppTheme.swift > "$work/AppTheme.swift"
cat > "$work/main.swift" <<'SWIFT'
import Foundation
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
