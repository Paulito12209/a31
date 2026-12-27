import Foundation

/// Schreiblogik des Notizblatts: Was passiert bei Enter, Rücktaste und den Bausteinen aus dem ＋-Menü?
/// Aufeinanderfolgende Textzeilen sind hier ein Block, damit man wie gewohnt markieren und einfügen kann.
public struct NoteEditor: Equatable {
    public struct Cursor: Equatable {
        public var block: UUID
        /// Stelle in UTF-16-Zeichen (so zählt UITextView)
        public var offset: Int
        public init(block: UUID, offset: Int) {
            self.block = block
            self.offset = offset
        }
    }

    public private(set) var blocks: [NoteBlock]

    public init(text: String) {
        blocks = []
        for b in NoteText.parse(text) {
            if b.kind == .text, let last = blocks.last, last.kind == .text {
                blocks[blocks.count - 1].text += "\n" + b.text
            } else {
                blocks.append(b)
            }
        }
    }

    public var text: String { NoteText.serialize(blocks) }

    private func index(_ id: UUID) -> Int? { blocks.firstIndex { $0.id == id } }
    private func length(_ s: String) -> Int { s.utf16.count }

    private func cut(_ s: String, at offset: Int) -> (String, String) {
        let i = String.Index(utf16Offset: max(0, min(offset, s.utf16.count)), in: s)
        return (String(s[..<i]), String(s[i...]))
    }

    public mutating func setText(_ t: String, of id: UUID) {
        guard let i = index(id) else { return }
        blocks[i].text = blocks[i].isCheck ? t.replacingOccurrences(of: "\n", with: " ") : t
    }

    public mutating func toggle(_ id: UUID) {
        guard let i = index(id), case .check(let done) = blocks[i].kind else { return }
        blocks[i].kind = .check(!done)
    }

    /// Enter in einer Checkbox: neue Checkbox darunter; in einer leeren: Liste beenden.
    public mutating func enter(in id: UUID, at offset: Int) -> Cursor? {
        guard let i = index(id), blocks[i].isCheck else { return nil }
        if blocks[i].text.isEmpty {
            blocks[i].kind = .text
            return tidy(focus: .init(block: id, offset: 0))
        }
        let (a, b) = cut(blocks[i].text, at: offset)
        blocks[i].text = a
        let next = NoteBlock(kind: .check(false), text: b)
        blocks.insert(next, at: i + 1)
        return .init(block: next.id, offset: 0)
    }

    /// Rücktaste ganz am Anfang eines Blocks.
    public mutating func backspaceAtStart(of id: UUID) -> Cursor? {
        guard let i = index(id) else { return nil }
        if blocks[i].isCheck {
            blocks[i].kind = .text
            return tidy(focus: .init(block: id, offset: 0))
        }
        guard i > 0 else { return nil }
        switch blocks[i - 1].kind {
        case .divider:
            blocks.remove(at: i - 1)
            return tidy(focus: .init(block: id, offset: 0))
        case .check:
            // erste Zeile des Texts rutscht in die Checkbox darüber
            let at = length(blocks[i - 1].text)
            var lines = blocks[i].text.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            blocks[i - 1].text += lines.removeFirst()
            let focus = Cursor(block: blocks[i - 1].id, offset: at)
            if let rest = lines.first { blocks[i].text = rest } else { blocks.remove(at: i) }
            return tidy(focus: focus)
        case .text:
            return tidy(focus: .init(block: id, offset: 0))
        }
    }

    /// Checkbox oder Trennlinie an der Schreibmarke einfügen (ohne Marke: am Ende).
    public mutating func insert(_ kind: NoteBlock.Kind, at cursor: Cursor?) -> Cursor? {
        let new = NoteBlock(kind: kind)
        guard let c = cursor, let i = index(c.block) else {
            if let last = blocks.last, last.kind == .text, last.text.isEmpty { blocks.removeLast() }
            blocks.append(new)
            return afterInsert(new)
        }
        guard blocks[i].kind == .text else {
            blocks.insert(new, at: i + 1)
            return afterInsert(new)
        }
        // Text an der Zeile mit der Marke teilen
        let (a, b) = cut(blocks[i].text, at: c.offset)
        let lineRest = b.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let before = a + (lineRest.first ?? "")
        let after = lineRest.count > 1 ? lineRest[1] : nil
        var parts: [NoteBlock] = []
        if before.hasSuffix("\n") {
            parts.append(NoteBlock(text: String(before.dropLast()), id: blocks[i].id))
        } else if !before.isEmpty {
            parts.append(NoteBlock(text: before, id: blocks[i].id))
        }
        parts.append(new)
        if let after { parts.append(NoteBlock(text: after)) }
        blocks.replaceSubrange(i...i, with: parts)
        return afterInsert(new)
    }

    private mutating func afterInsert(_ new: NoteBlock) -> Cursor? {
        blocks = NoteText.withTrailingText(blocks)
        if new.isCheck { return .init(block: new.id, offset: 0) }
        guard let i = index(new.id) else { return nil }
        if blocks[i + 1].kind == .divider { blocks.insert(NoteBlock(), at: i + 1) }
        return .init(block: blocks[i + 1].id, offset: 0)
    }

    /// Benachbarte Textblöcke zusammenlegen und die Schreibmarke mitnehmen.
    private mutating func tidy(focus: Cursor) -> Cursor {
        var focus = focus
        var out: [NoteBlock] = []
        for b in blocks {
            if b.kind == .text, let last = out.last, last.kind == .text {
                if focus.block == b.id { focus = .init(block: last.id, offset: length(last.text) + 1 + focus.offset) }
                out[out.count - 1].text += "\n" + b.text
            } else {
                out.append(b)
            }
        }
        blocks = NoteText.withTrailingText(out)
        return focus
    }
}
