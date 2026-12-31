import Foundation

/// Auf unscharfen Fotos verschwinden zuerst Punkt und Doppelpunkt: „06 00-14:00“, „07 50“, „So 10 01“.
/// Setzt nur solche Trennzeichen wieder ein. Ziffern werden nie geändert oder ergänzt.
enum PlanRepair {
    private static let gap = #"\s*[.:;,\-]?\s*"#
    static let time = Pattern(#"(?<![\d.,:])(\d{2})"# + gap + #"(\d{2})\s*[~:–—\-]\s*(\d{2})"# + gap + #"(\d{2})(?!\d)(?!\s*[.,]?\s*\d{4})"#)
    static let day = Pattern(#"\b(Mo|Di|Mi|Do|Fr|Sa|So)[.:]?\s*(\d{2})\s*[.,/]?\s*(\d{2})(?!\d)"#, ignoreCase: true)
    private static let hours = Pattern(#"(?<![\d.,:\-])(\d{2})\s(\d{2})(?![\d.,:\-])"#)
    private static let onlyHours = Pattern(#"^\s*\|?\s*(\d{2})\s*(\d{2})\s*\|?\s*$"#)

    static func fix(_ text: String) -> String {
        guard text.contains(where: \.isNumber) else { return text }
        var out = replace(day, in: text) { m in
            guard let d = Int(m[2]), let month = Int(m[3]), (1...31).contains(d), (1...12).contains(month) else { return nil }
            return "\(m[1]) \(m[2]).\(m[3])"
        }
        out = replace(time, in: out) { m in
            // Zeiten im Plan liegen auf fünf Minuten; das schließt Jahreszahlen und andere Nummern aus
            guard PlanText.normalizeTime(m[1], m[2]) != nil, PlanText.normalizeTime(m[3], m[4]) != nil,
                  let a = Int(m[2]), let b = Int(m[4]), a % 5 == 0, b % 5 == 0 else { return nil }
            return "\(m[1]):\(m[2])-\(m[3]):\(m[4])"
        }
        let isDay = PlanPattern.day.test(out)
        guard !isDay else { return out }
        return replace(PlanPattern.time.test(out) ? hours : onlyHours, in: out) { m in
            guard let h = Int(m[1]), h <= 24 else { return nil }
            return "\(m[1]).\(m[2])"
        }
    }

    private static func replace(_ pattern: Pattern, in text: String, with new: ([String]) -> String?) -> String {
        var out = text
        for m in pattern.matches(text).reversed() {
            if let fixed = new(m.groups) { out.replaceSubrange(m.range, with: fixed) }
        }
        return out
    }
}

extension ReaderResult {
    /// Dasselbe mit wieder eingesetzten Trennzeichen
    func repaired() -> ReaderResult {
        var r = self
        for t in r.tables.indices { for c in r.tables[t].cells.indices { r.tables[t].cells[c].text = PlanRepair.fix(r.tables[t].cells[c].text) } }
        for l in r.lines.indices { r.lines[l].text = PlanRepair.fix(r.lines[l].text) }
        return r
    }
}
