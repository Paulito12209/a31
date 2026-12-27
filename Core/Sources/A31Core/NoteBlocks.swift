import Foundation

/// Notiztext als Blöcke. Gespeichert wird ein einziger Text:
/// `[ ] Aufgabe` / `[x] erledigt` = Checkbox, `---` = Trennlinie, sonst Text. Eine Zeile = ein Block.
public struct NoteBlock: Identifiable, Equatable {
    public enum Kind: Equatable {
        case text, divider
        case check(Bool)
    }

    public var id: UUID
    public var kind: Kind
    public var text: String

    public init(kind: Kind = .text, text: String = "", id: UUID = UUID()) {
        self.id = id
        self.kind = kind
        self.text = text
    }

    public var isCheck: Bool { if case .check = kind { return true } else { return false } }
}

public enum NoteText {
    static func parseLine(_ line: String) -> NoteBlock {
        if line.hasPrefix("---"), line.dropFirst(3).allSatisfy(\.isWhitespace) { return NoteBlock(kind: .divider) }
        for (mark, done) in [("[ ]", false), ("[x]", true), ("[X]", true), ("[]", false)] where line.hasPrefix(mark) {
            let rest = line.dropFirst(mark.count)
            if rest.isEmpty { return NoteBlock(kind: .check(done)) }
            if rest.first == " " { return NoteBlock(kind: .check(done), text: String(rest.dropFirst())) }
        }
        return NoteBlock(text: line)
    }

    public static func parse(_ text: String) -> [NoteBlock] {
        withTrailingText(text.split(separator: "\n", omittingEmptySubsequences: false).map { parseLine(String($0)) })
    }

    /// Am Ende immer ein Textblock, damit man unter Checkbox oder Linie weiterschreiben kann.
    public static func withTrailingText(_ blocks: [NoteBlock]) -> [NoteBlock] {
        blocks.last?.kind == .text ? blocks : blocks + [NoteBlock()]
    }

    public static func serialize(_ blocks: [NoteBlock]) -> String {
        var list = blocks
        if let last = list.last, last.kind == .text, last.text.isEmpty { list.removeLast() }
        return list.map { b in
            switch b.kind {
            case .divider: return "---"
            case .check(let done): return "\(done ? "[x]" : "[ ]") \(b.text.replacingOccurrences(of: "\n", with: " "))"
            case .text: return b.text
            }
        }.joined(separator: "\n")
    }

    /// Für Vorschau und Suche: ohne Markierungen und Trennlinien.
    public static func plain(_ text: String) -> String {
        text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { parseLine(String($0)) }
            .filter { $0.kind != .divider }
            .map(\.text)
            .joined(separator: "\n")
    }
}
