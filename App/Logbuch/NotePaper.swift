import A31Core
import SwiftUI
import UIKit

/// Text und Checkboxen auf dem linierten Blatt. Jeder Block ist ein Vielfaches einer Zeile hoch, so sitzt die Schrift auf den Linien.
struct NotePaper: View {
    @Binding var editor: NoteEditor
    /// hierhin soll die Schreibmarke springen
    @Binding var focus: NoteEditor.Cursor?
    /// hier steht sie gerade
    @Binding var cursor: NoteEditor.Cursor?
    let line: CGFloat
    /// ob gerade in einem Block geschrieben wird
    let onEditing: (Bool) -> Void
    let changed: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(editor.blocks) { b in
                switch b.kind {
                case .divider:
                    Rectangle().fill(Theme.muted.opacity(0.6)).frame(height: 2).frame(height: line)
                        .contentShape(Rectangle())
                        .onTapGesture { focusAfter(b.id) }
                        .accessibilityLabel("Trennlinie")
                case .check(let done):
                    HStack(alignment: .top, spacing: 8) {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            editor.toggle(b.id)
                            changed()
                        } label: {
                            Image(systemName: done ? "checkmark.square.fill" : "square").font(.system(size: line * 0.78, weight: .medium)).foregroundStyle(done ? Theme.sky : Theme.text)
                                .frame(width: line, height: line, alignment: .leading)
                                .contentShape(Rectangle().inset(by: -9))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(done ? "Erledigt" : "Offen")
                        field(b, struck: done)
                    }
                case .text:
                    field(b, struck: false)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .onTapGesture {
            // Leere Fläche unter dem Text: am Ende weiterschreiben
            if let last = editor.blocks.last { focus = .init(block: last.id, offset: last.text.utf16.count) }
        }
    }

    private func focusAfter(_ id: UUID) {
        guard let i = editor.blocks.firstIndex(where: { $0.id == id }), i + 1 < editor.blocks.count else { return }
        focus = .init(block: editor.blocks[i + 1].id, offset: 0)
    }

    private func field(_ b: NoteBlock, struck: Bool) -> some View {
        RuledField(
            id: b.id, text: b.text, line: line, look: struck ? .done : .body,
            label: b.isCheck ? "Aufgabe" : "Notiz",
            placeholder: editor.blocks.count == 1 ? "Was möchtest du festhalten?" : "",
            entersNext: b.isCheck,
            focus: $focus,
            onChange: { text in
                editor.setText(text, of: b.id)
                changed()
            },
            onEditing: onEditing,
            onCursor: { cursor = .init(block: b.id, offset: $0) },
            onEnter: { offset in
                focus = editor.enter(in: b.id, at: offset)
                changed()
            },
            onBackspace: {
                guard let next = editor.backspaceAtStart(of: b.id) else { return }
                focus = next
                changed()
            }
        )
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Textfeld, dessen Schrift auf den Linien sitzt: Titel, Notizblock oder Notiz zu einem Bild.
/// UITextView, weil SwiftUI die Rücktaste am Zeilenanfang nicht meldet.
struct RuledField: UIViewRepresentable {
    enum Look { case title, body, done }

    let id: UUID
    let text: String
    let line: CGFloat
    var look = Look.body
    /// für VoiceOver
    let label: String
    var placeholder = ""
    /// Enter fügt keine neue Zeile ein, sondern ruft `onEnter`
    var entersNext = false
    @Binding var focus: NoteEditor.Cursor?
    let onChange: (String) -> Void
    let onEditing: (Bool) -> Void
    var onCursor: (Int) -> Void = { _ in }
    var onEnter: (Int) -> Void = { _ in }
    var onBackspace: () -> Void = {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> RuledTextView {
        let v = RuledTextView()
        v.delegate = context.coordinator
        v.isScrollEnabled = false
        v.backgroundColor = .clear
        v.textContainerInset = .zero
        v.textContainer.lineFragmentPadding = 0
        v.adjustsFontForContentSizeCategory = false // Größe kommt über `line`
        v.clipsToBounds = false // große Titelschrift ragt etwas über ihre Zeile
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        v.onBackspaceAtStart = { [weak coordinator = context.coordinator] in coordinator?.parent.onBackspace() }
        return v
    }

    func updateUIView(_ v: RuledTextView, context: Context) {
        context.coordinator.parent = self
        let style = RuledTextView.Style(line: line, look: look)
        // Während japanischer/chinesischer Eingabe oder Diktat nicht dazwischenfunken
        if v.style != style || (v.text != text && v.markedTextRange == nil) { v.show(text, style: style) }
        v.placeholder = placeholder
        v.accessibilityLabel = label
        v.returnKeyType = look == .title ? .next : .default
        guard let want = focus, want.block == id else { return }
        DispatchQueue.main.async {
            guard focus == want else { return }
            focus = nil
            v.becomeFirstResponder()
            let at = min(want.offset, (v.text as NSString).length)
            v.selectedRange = NSRange(location: at, length: 0)
            v.revealCursor()
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: RuledTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let height = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        return CGSize(width: width, height: max(1, (height / line).rounded()) * line)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: RuledField
        init(_ parent: RuledField) { self.parent = parent }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            guard parent.entersNext, text == "\n" else { return true }
            if range.length > 0 {
                // Markierten Text ersetzt Enter wie gewohnt: erst löschen, dann teilen
                parent.onChange((textView.text as NSString).replacingCharacters(in: range, with: ""))
            }
            parent.onEnter(range.location)
            return false
        }

        func textViewDidChange(_ textView: UITextView) {
            parent.onChange(textView.text)
            (textView as? RuledTextView)?.revealCursor()
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            if textView.isFirstResponder { parent.onCursor(textView.selectedRange.location) }
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            parent.onEditing(true)
            parent.onCursor(textView.selectedRange.location)
            (textView as? RuledTextView)?.revealCursor()
        }

        func textViewDidEndEditing(_ textView: UITextView) { parent.onEditing(false) }
    }
}

final class RuledTextView: UITextView {
    struct Style: Equatable {
        let line: CGFloat
        let look: RuledField.Look
    }

    var onBackspaceAtStart: () -> Void = {}
    private(set) var style: Style?
    private let hint = UILabel()

    var placeholder = "" {
        didSet {
            hint.text = placeholder
            updateHint()
        }
    }

    init() {
        super.init(frame: .zero, textContainer: nil)
        hint.isAccessibilityElement = false
        hint.textColor = UIColor(Theme.muted).withAlphaComponent(0.7)
        addSubview(hint)
        NotificationCenter.default.addObserver(self, selector: #selector(updateHint), name: UITextView.textDidChangeNotification, object: self)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("nicht benutzt") }

    @objc private func updateHint() { hint.isHidden = placeholder.isEmpty || !text.isEmpty }

    override func layoutSubviews() {
        super.layoutSubviews()
        hint.frame = CGRect(x: 0, y: 0, width: bounds.width, height: style?.line ?? Paper.line)
    }

    func show(_ text: String, style: Style) {
        self.style = style
        let title = style.look == .title
        // Sehr große Schrift: der Titel muss nicht noch weiter wachsen als der Text
        let size = title ? min(style.line * 0.96, max(44, style.line * 0.75)) : style.line * 0.75
        let font = UIFont(name: title ? "Outfit-Bold" : "Outfit-Regular", size: size) ?? .systemFont(ofSize: size)
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = style.line
        paragraph.maximumLineHeight = style.line // kein baselineOffset: das macht die Zeilen kürzer als den Linienabstand
        var look: [NSAttributedString.Key: Any] = [
            .font: font, .paragraphStyle: paragraph,
            .foregroundColor: UIColor(style.look == .done ? Theme.muted : Theme.text),
        ]
        if style.look == .done { look[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        let selection = selectedRange
        attributedText = NSAttributedString(string: text, attributes: look)
        typingAttributes = look
        if isFirstResponder { selectedRange = NSRange(location: min(selection.location, (text as NSString).length), length: 0) }
        hint.font = font
        updateHint()
        invalidateIntrinsicContentSize()
    }

    override func deleteBackward() {
        if selectedRange == NSRange(location: 0, length: 0) { onBackspaceAtStart() } else { super.deleteBackward() }
    }

    /// Die Schreibmarke über der Tastatur halten, auch in langen Notizen.
    func revealCursor() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isFirstResponder, let end = self.selectedTextRange?.end else { return }
            var parent = self.superview
            while let p = parent, !(p is UIScrollView) { parent = p.superview }
            guard let scroll = parent as? UIScrollView else { return }
            scroll.layoutIfNeeded()
            let caret = self.convert(self.caretRect(for: end), to: scroll)
            guard caret.minY.isFinite, caret.height.isFinite else { return }
            scroll.scrollRectToVisible(caret.insetBy(dx: 0, dy: -44), animated: true)
        }
    }
}
