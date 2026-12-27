import A31Core
import PhotosUI
import SwiftUI

/// Ein Eintrag als ganzes liniertes Blatt: Datum, Titel, Text mit Checkboxen, Notizen zu den Bildern.
/// Die Bilder liegen unten in einer schwebenden Leiste. Speichert von selbst.
struct NoteView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(TabBarState.self) private var tabBar
    let entryId: String

    @State private var entry: LogEntry?
    @State private var title = ""
    @State private var editor = NoteEditor(text: "")
    @State private var noteId: String?
    /// Notizen zu Bildern; ältere Einträge können auch mehrere Textteile haben. Leere stehen nicht auf dem Blatt.
    @State private var captions: [String: NoteBlock] = [:]
    @State private var focus: NoteEditor.Cursor?
    @State private var cursor: NoteEditor.Cursor?
    /// hier wird gerade geschrieben
    @State private var writing: Part?
    @State private var titleId = UUID()
    @State private var pageHeight: CGFloat = 0
    @State private var viewer: ImageStart?
    @State private var camera = false
    @State private var pickPhotos = false
    @State private var picked: [PhotosPickerItem] = []
    @State private var askDelete = false
    @State private var deletingImage: LogImage?
    @State private var saving: Task<Void, Never>?
    @State private var deleted = false
    @State private var busy = false
    @ScaledMetric(relativeTo: .body) private var scaledLine = Paper.line

    private enum Part { case title, text, caption }

    struct ImageStart: Identifiable {
        let index: Int
        var id: Int { index }
    }

    /// ganze Punkte, damit die Linien scharf bleiben
    private var line: CGFloat { scaledLine.rounded() }
    private var images: [LogImage] { entry?.images ?? [] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let entry {
                    Text(Dates.shortDateTime(entry.createdAt)).font(.app(13, .semibold)).foregroundStyle(Theme.muted)
                        .lineLimit(1).minimumScaleFactor(0.5).frame(height: line)
                }
                titleField.padding(.bottom, line)
                NotePaper(editor: $editor, focus: $focus, cursor: $cursor, line: line, onEditing: { editing($0, .text) }, changed: scheduleSave)
                    .padding(.bottom, shownCaptions.isEmpty ? 0 : line)
                captionFields
            }
            .padding(.leading, Paper.textLeading).padding(.trailing, Theme.screenPadding)
            .padding(.top, 28).padding(.bottom, line)
            .frame(maxWidth: .infinity, minHeight: pageHeight, alignment: .topLeading)
            .background {
                // Leere Fläche unter dem Text: am Ende weiterschreiben
                if captions.isEmpty { Color.clear.contentShape(Rectangle()).onTapGesture(perform: writeAtEnd).accessibilityHidden(true) }
            }
            .background(alignment: .top) { Color.clear.ruledPaper(line: line).padding(.top, 28) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pageHeight = $0 }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ZStack(alignment: .bottom) {
                if writing != nil { writingBar.transition(.opacity) } else { imageBar.transition(.move(edge: .bottom).combined(with: .opacity)) }
            }
            .animation(.easeOut(duration: 0.24), value: writing == nil)
        }
        .background(Theme.paper.ignoresSafeArea())
        .toolbarVisibility(.hidden, for: .navigationBar)
        .swipeBackWithoutBar()
        .onAppear(perform: load)
        .onDisappear(perform: leave)
        .onChange(of: phase) { _, new in if new != .active { save() } }
        .onChange(of: picked) { _, items in add(items) }
        .photosPicker(isPresented: $pickPhotos, selection: $picked, maxSelectionCount: 10, matching: .images)
        .fullScreenCover(isPresented: $camera) {
            CameraView { data in
                camera = false
                if let data { add([data]) }
            }
            .ignoresSafeArea()
        }
        .fullScreenCover(item: $viewer) { start in
            ImagePager(images: images, start: start.index, onNote: addCaption) { deletingImage = $0 }
        }
        .alert("Eintrag löschen?", isPresented: $askDelete) {
            Button("Abbrechen", role: .cancel) {}
            Button("Löschen", role: .destructive) {
                deleted = true
                saving?.cancel()
                model.deleteEntry(entryId)
                dismiss()
            }
        } message: {
            Text(images.isEmpty ? "Der Text wird endgültig gelöscht." : "Text und Bilder werden endgültig gelöscht.")
        }
        .alert("Bild löschen?", isPresented: Binding(get: { deletingImage != nil }, set: { if !$0 { deletingImage = nil } }), presenting: deletingImage) { image in
            Button("Abbrechen", role: .cancel) {}
            Button("Löschen", role: .destructive) {
                model.deleteImage(image)
                withAnimation { reloadImages() }
            }
        }
    }

    // MARK: Blatt

    private var titleField: some View {
        RuledField(
            id: titleId, text: title, line: line, look: .title, label: "Titel", placeholder: "Titel", entersNext: true, focus: $focus,
            onChange: { new in
                title = new.replacingOccurrences(of: "\n", with: " ")
                scheduleSave()
            },
            onEditing: { editing($0, .title) },
            onEnter: { _ in
                if let first = editor.blocks.first(where: { $0.kind != .divider }) { focus = .init(block: first.id, offset: 0) }
            }
        )
        .accessibilityAddTraits(.isHeader)
    }

    private func editing(_ on: Bool, _ part: Part) {
        if on { writing = part } else if writing == part { writing = nil }
    }

    private func writeAtEnd() {
        if let last = editor.blocks.last { focus = .init(block: last.id, offset: last.text.utf16.count) }
    }

    // MARK: Leisten

    private var header: some View {
        HStack {
            Button { dismiss() } label: { headerIcon("chevron.left").frame(width: 48) }
                .paperPill()
                .accessibilityLabel("Zurück")
            Spacer()
            HStack(spacing: 0) {
                ShareLink(item: shareText) { headerIcon("square.and.arrow.up") }
                    .disabled(shareText.isEmpty).opacity(shareText.isEmpty ? 0.4 : 1)
                    .accessibilityLabel("Text teilen")
                Menu {
                    Button("Löschen", systemImage: "trash", role: .destructive) { askDelete = true }
                } label: { headerIcon("ellipsis") }
                    .accessibilityLabel("Mehr")
            }
            .padding(.horizontal, 2)
            .paperPill()
        }
        .buttonStyle(PressableCard())
        .padding(.horizontal, 16).padding(.top, 8)
    }

    private func headerIcon(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 19, weight: .medium)).foregroundStyle(Theme.text)
            .frame(width: 45, height: 48).contentShape(Rectangle())
    }

    /// Über der Tastatur. Die Tastaturleiste von SwiftUI erscheint nur bei SwiftUI-Feldern, nicht beim Notizblatt.
    private var writingBar: some View {
        HStack(spacing: 4) {
            // Checkbox und Trennlinie gibt es nur im Text, nicht in der Notiz zu einem Bild
            if writing != .caption {
                barIcon("Checkbox", "checklist") { insert(.check(false)) }
                barIcon("Trennlinie", "minus") { insert(.divider) }
            }
            Spacer()
            Button("Fertig") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
                .font(.app(16, .semibold)).padding(.horizontal, 14).frame(minHeight: 44)
        }
        .foregroundStyle(Theme.text)
        .padding(.horizontal, 8)
        .background(Theme.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.border))
        .padding(.horizontal, Theme.screenPadding).padding(.vertical, 8)
    }

    private func barIcon(_ label: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 18, weight: .semibold)).frame(width: 48, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }

    private var shareText: String {
        ([title, editor.blocks.map { b in
            switch b.kind {
            case .check(let done): return "\(done ? "☑" : "☐") \(b.text)"
            case .divider: return "—"
            case .text: return b.text
            }
        }.joined(separator: "\n")] + shownCaptions.map { captions[$0.id]?.text ?? "" }).filter { !$0.isEmpty }.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func insert(_ kind: NoteBlock.Kind) {
        focus = editor.insert(kind, at: cursor)
        scheduleSave()
    }

    // MARK: Bilder

    /// Vorschau (öffnet die Bilder groß), Mediathek und Kamera.
    private var imageBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                if images.isEmpty {
                    libraryButton { HStack(spacing: 12) { thumbs; imageText } }
                } else {
                    Button { viewer = ImageStart(index: 0) } label: { thumbs.padding(.trailing, 12).contentShape(Rectangle()) }
                        .accessibilityLabel(images.count == 1 ? "1 Bild groß ansehen" : "\(images.count) Bilder groß ansehen")
                    libraryButton { imageText }
                }
            }
            Button { if CameraView.isAvailable { camera = true } else { pickPhotos = true } } label: {
                Image(systemName: "camera").font(.system(size: 23, weight: .medium)).foregroundStyle(Theme.onPrimary)
                    .frame(width: 60, height: 60).background(Theme.primary, in: Circle())
            }
            .accessibilityLabel("Foto aufnehmen")
        }
        .buttonStyle(PressableCard())
        .padding(.leading, 11).padding(.trailing, 9)
        .frame(height: 76)
        .paperPill()
        .shadow(color: Theme.navy.opacity(0.12), radius: 12, y: 8)
        .padding(.horizontal, 12)
        .padding(.top, 8)
        // gleicher Abstand nach unten wie die Hauptnavigation
        .padding(.bottom, tabBar.space - FloatingTabBar.height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Bilder")
    }

    private func libraryButton<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        Button { pickPhotos = true } label: { content().frame(maxWidth: .infinity, minHeight: 60, alignment: .leading).contentShape(Rectangle()) }
            .accessibilityLabel("Bild aus der Mediathek hinzufügen")
    }

    private var imageText: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(images.isEmpty ? "Bild hinzufügen" : "\(images.count == 1 ? "1 Bild" : "\(images.count) Bilder") · Mediathek")
                .font(.app(16, .semibold)).foregroundStyle(Theme.text)
            Text("nur auf diesem iPhone").font(.app(13, relativeTo: .footnote)).foregroundStyle(Theme.muted)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var thumbs: some View {
        ZStack(alignment: .topLeading) {
            if images.count > 1 { thumb(images[1]).rotationEffect(.degrees(8)).offset(x: 14, y: 2) }
            if let first = images.first {
                thumb(first).offset(x: 4, y: 6)
            } else {
                Image(systemName: "photo").font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.text)
                    .frame(width: 46, height: 54)
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                    .opacity(busy ? 0 : 1)
                    .offset(x: 4, y: 6)
            }
            if busy { ProgressView().frame(width: 46, height: 54).offset(x: 4, y: 6) }
        }
        .frame(width: 70, height: 62, alignment: .topLeading)
    }

    private func thumb(_ image: LogImage) -> some View {
        LocalImage(file: image.file, edge: 400).frame(width: 46, height: 54)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.surface, lineWidth: 2))
    }

    /// Weitere Textteile, dann die Notizen in der Reihenfolge der Bilder.
    private var shownCaptions: [LogNote] {
        let notes = (entry?.notes ?? []).filter { $0.id != noteId && captions[$0.id] != nil }
        return notes.filter { imageIndex($0) == nil } + notes.filter { imageIndex($0) != nil }.sorted { imageIndex($0)! < imageIndex($1)! }
    }

    private func imageIndex(_ note: LogNote) -> Int? { images.firstIndex { $0.id == note.imageId } }

    @ViewBuilder
    private var captionFields: some View {
        ForEach(shownCaptions) { n in
            if let block = captions[n.id] {
                let number = imageIndex(n).map { $0 + 1 }
                VStack(alignment: .leading, spacing: 0) {
                    if let number {
                        Text("Zu Bild \(number)").font(.app(13, .semibold)).foregroundStyle(Theme.muted)
                            .lineLimit(1).frame(height: line).accessibilityAddTraits(.isHeader)
                    }
                    RuledField(
                        id: block.id, text: block.text, line: line, label: number.map { "Notiz zu Bild \($0)" } ?? "Notiz", placeholder: "Notiz", focus: $focus,
                        onChange: { text in
                            captions[n.id]?.text = text
                            scheduleSave()
                        },
                        onEditing: { editing($0, .caption) }
                    )
                }
                .padding(.top, line)
            }
        }
    }

    private func addCaption(_ image: LogImage) {
        var id = entry?.notes.first { $0.imageId == image.id }?.id
        if id == nil {
            id = model.change { try $0.addNote(to: entryId, imageId: image.id) }
            reloadImages()
        }
        guard let id else { return }
        let block = captions[id] ?? NoteBlock()
        captions[id] = block
        focus = .init(block: block.id, offset: block.text.utf16.count)
    }

    private func add(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        picked = []
        busy = true
        Task {
            var data: [Data] = []
            for i in items { if let d = try? await i.loadTransferable(type: Data.self) { data.append(d) } }
            if data.count < items.count { model.problem = "Nicht alle Bilder konnten geladen werden. Liegen sie in iCloud, brauchst du kurz Internet." }
            add(data)
        }
    }

    private func add(_ data: [Data]) {
        busy = true
        Task {
            await model.addImages(data, to: entryId)
            busy = false
            withAnimation { reloadImages() }
        }
    }

    // MARK: Laden und Speichern

    private func load() {
        guard entry == nil, let e = try? model.store?.logEntry(entryId) else { return }
        entry = e
        title = e.title
        let main = e.notes.first { $0.imageId == nil }
        noteId = main?.id
        editor = NoteEditor(text: main?.text ?? "")
        for n in e.notes where n.id != noteId && !n.text.isEmpty { captions[n.id] = NoteBlock(text: n.text) }
    }

    private func reloadImages() {
        guard let e = try? model.store?.logEntry(entryId) else { return }
        entry?.images = e.images
        entry?.notes = e.notes
    }

    private func scheduleSave() {
        saving?.cancel()
        saving = Task {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { save() }
        }
    }

    private func save() {
        guard !deleted, let old = entry else { return }
        let text = editor.text
        let changedTitle = old.title != title
        let changedText = noteId == nil ? !text.isEmpty : old.notes.first { $0.id == noteId }?.text != text
        let changedCaptions = captions.filter { id, b in old.notes.first { $0.id == id }?.text != b.text }
        guard changedTitle || changedText || !changedCaptions.isEmpty else { return }
        let id = model.change { store -> String? in
            if changedTitle { try store.setTitle(title, of: entryId) }
            var target = noteId
            if changedText {
                if target == nil { target = try store.addNote(to: entryId, imageId: nil) }
                if let target { try store.setText(text, ofNote: target) }
            }
            for (n, b) in changedCaptions { try store.setText(b.text, ofNote: n) }
            return target
        }
        guard let id else { return }
        noteId = id
        entry?.title = title
        reloadImages()
    }

    /// Beim Verlassen sichern; ein ganz leerer Eintrag verschwindet wieder.
    private func leave() {
        guard !deleted, viewer == nil, !camera, !pickPhotos else { return }
        saving?.cancel()
        save()
        guard !busy, let e = try? model.store?.logEntry(entryId) else { return }
        if e.title.isEmpty, e.images.isEmpty, e.notes.allSatisfy({ $0.text.isEmpty }) { model.deleteEntry(entryId) }
    }
}

/// Bilder groß, seitlich wischbar, jedes für sich vergrößerbar.
struct ImagePager: View {
    @Environment(\.dismiss) private var dismiss
    let images: [LogImage]
    let start: Int
    let onNote: (LogImage) -> Void
    let onDelete: (LogImage) -> Void
    @State private var page: Int?
    @State private var chrome = true

    init(images: [LogImage], start: Int, onNote: @escaping (LogImage) -> Void, onDelete: @escaping (LogImage) -> Void) {
        self.images = images
        self.start = start
        self.onNote = onNote
        self.onDelete = onDelete
        _page = State(initialValue: start)
    }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Array(images.enumerated()), id: \.offset) { _, image in
                    FullImage(file: image.file) { withAnimation(.easeInOut(duration: 0.2)) { chrome.toggle() } }
                        .containerRelativeFrame([.horizontal, .vertical])
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $page)
        .scrollIndicators(.hidden)
        .ignoresSafeArea()
        .background(Color.black.ignoresSafeArea())
        .overlay(alignment: .top) {
            if chrome {
                HStack(spacing: 10) {
                    RoundIcon(icon: "xmark", label: "Schließen") { dismiss() }
                    Spacer()
                    RoundIcon(icon: "text.bubble", label: "Notiz zum Bild") { close(then: onNote) }
                    RoundIcon(icon: "trash", label: "Bild löschen") { close(then: onDelete) }
                }
                .overlay {
                    if images.count > 1 { Text("\((page ?? start) + 1) / \(images.count)").font(.app(16, .semibold)).monospacedDigit().foregroundStyle(.white) }
                }
                .padding(.horizontal, 16).padding(.top, 8)
                .transition(.opacity)
            }
        }
        .statusBarHidden(!chrome)
    }

    /// Rückfrage oder Tastatur erst zeigen, wenn die Ansicht zu ist.
    private func close(then action: @escaping (LogImage) -> Void) {
        let i = page ?? start
        dismiss()
        if images.indices.contains(i) { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { action(images[i]) } }
    }
}

struct RoundIcon: View {
    let icon: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white).frame(width: 46, height: 46).background(.black.opacity(0.5), in: Circle())
        }
        .accessibilityLabel(label)
    }
}

private struct FullImage: View {
    let file: String
    let onTap: () -> Void
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image { ZoomView(image: image, onTap: onTap) } else { ProgressView().tint(.white) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task { image = await ImageStore.load(file, edge: 2048) }
    }
}
