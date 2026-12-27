import A31Core
import PhotosUI
import SwiftUI

/// Ein Eintrag: Titel, liniertes Blatt mit Text und Checkboxen, Bilder. Speichert von selbst.
struct NoteView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    let entryId: String

    @State private var entry: LogEntry?
    @State private var title = ""
    @State private var editor = NoteEditor(text: "")
    @State private var noteId: String?
    /// Ältere Einträge können mehrere Textteile haben; sie werden darunter angezeigt
    @State private var captions: [String: String] = [:]
    @State private var focus: NoteEditor.Cursor?
    @State private var cursor: NoteEditor.Cursor?
    @FocusState private var titleFocused: Bool
    /// Schreibmarke steht im Notizblatt
    @State private var writing = false
    @State private var viewer: ImageStart?
    @State private var camera = false
    @State private var pickPhotos = false
    @State private var picked: [PhotosPickerItem] = []
    @State private var askDelete = false
    @State private var deletingImage: LogImage?
    @State private var saving: Task<Void, Never>?
    @State private var deleted = false
    @State private var busy = false
    @ScaledMetric(relativeTo: .body) private var line: CGFloat = 28

    struct ImageStart: Identifiable {
        let index: Int
        var id: Int { index }
    }

    private var images: [LogImage] { entry?.images ?? [] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !images.isEmpty || busy { imageRow }
                VStack(alignment: .leading, spacing: 0) {
                    TextField("Titel", text: $title, axis: .vertical)
                        .font(.app(24, .bold, relativeTo: .title2)).foregroundStyle(Theme.text)
                        .focused($titleFocused)
                        .submitLabel(.next)
                        .padding(.bottom, 12)
                        .onChange(of: title) { _, new in
                            if new.contains("\n") {
                                title = new.replacingOccurrences(of: "\n", with: "")
                                titleFocused = false
                                if let first = editor.blocks.first(where: { $0.kind != .divider }) { focus = .init(block: first.id, offset: 0) }
                            }
                            scheduleSave()
                        }
                    NotePaper(editor: $editor, focus: $focus, cursor: $cursor, writing: $writing, line: line, changed: scheduleSave)
                }
                .padding(18)
                .background(Theme.paper, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                captionFields
                if let entry { Text(Dates.shortDateTime(entry.createdAt)).font(.app(13, relativeTo: .caption)).foregroundStyle(Theme.muted).frame(maxWidth: .infinity) }
            }
            .padding(Theme.screenPadding)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) { writingBar }
        .background(Theme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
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
            ImagePager(images: images, start: start.index) { deletingImage = $0 }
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

    // MARK: Leiste

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Menu {
                if CameraView.isAvailable { Button("Foto aufnehmen", systemImage: "camera") { camera = true } }
                Button("Aus Fotos wählen", systemImage: "photo.on.rectangle") { pickPhotos = true }
            } label: { Label("Bild hinzufügen", systemImage: "photo.badge.plus") }
            Menu {
                if !shareText.isEmpty { ShareLink(item: shareText) { Label("Text teilen", systemImage: "square.and.arrow.up") } }
                Button("Löschen", systemImage: "trash", role: .destructive) { askDelete = true }
            } label: { Label("Mehr", systemImage: "ellipsis.circle") }
        }
    }

    /// Über der Tastatur. Die Tastaturleiste von SwiftUI erscheint nur bei SwiftUI-Feldern, nicht beim Notizblatt.
    @ViewBuilder
    private var writingBar: some View {
        if writing || titleFocused {
            HStack(spacing: 4) {
                barIcon("Checkbox", "checklist") { insert(.check(false)) }
                barIcon("Trennlinie", "minus") { insert(.divider) }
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
    }

    private func barIcon(_ label: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 18, weight: .semibold)).frame(width: 48, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }

    private var shareText: String {
        [title, editor.blocks.map { b in
            switch b.kind {
            case .check(let done): return "\(done ? "☑" : "☐") \(b.text)"
            case .divider: return "—"
            case .text: return b.text
            }
        }.joined(separator: "\n")].joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func insert(_ kind: NoteBlock.Kind) {
        focus = editor.insert(kind, at: cursor)
        scheduleSave()
    }

    // MARK: Bilder

    private var imageRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(Array(images.enumerated()), id: \.element.id) { i, image in
                    Button { viewer = ImageStart(index: i) } label: {
                        LocalImage(file: image.file).frame(width: 132, height: 168).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(PressableCard())
                    .contextMenu {
                        Button("Notiz zum Bild", systemImage: "text.bubble") { addCaption(image) }
                        Button("Bild löschen", systemImage: "trash", role: .destructive) { deletingImage = image }
                    }
                    .accessibilityLabel("Bild \(i + 1) von \(images.count)")
                }
                if busy { ProgressView().frame(width: 80, height: 168) }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    /// Notizen zu einzelnen Bildern und weitere Textteile.
    @ViewBuilder
    private var captionFields: some View {
        ForEach((entry?.notes ?? []).filter { $0.id != noteId }) { n in
            VStack(alignment: .leading, spacing: 6) {
                if let id = n.imageId, let i = images.firstIndex(where: { $0.id == id }) {
                    Text("Zu Bild \(i + 1)").font(.app(14, .semibold, relativeTo: .footnote)).foregroundStyle(Theme.muted)
                }
                TextField("Notiz", text: Binding(get: { captions[n.id] ?? n.text }, set: { captions[n.id] = $0; scheduleSave() }), axis: .vertical)
                    .font(.app(16)).foregroundStyle(Theme.text)
            }
            .card(Theme.paper, padding: 16)
        }
    }

    private func addCaption(_ image: LogImage) {
        guard entry?.notes.contains(where: { $0.imageId == image.id }) != true else { return }
        model.change { try $0.addNote(to: entryId, imageId: image.id) }
        withAnimation { reloadImages() }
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
        if e.title.isEmpty, e.images.isEmpty, e.notes.allSatisfy({ $0.text.isEmpty }) { titleFocused = true }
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
        let changedCaptions = captions.filter { id, t in old.notes.first { $0.id == id }?.text != t }
        guard changedTitle || changedText || !changedCaptions.isEmpty else { return }
        let id = model.change { store -> String? in
            if changedTitle { try store.setTitle(title, of: entryId) }
            var target = noteId
            if changedText {
                if target == nil { target = try store.addNote(to: entryId, imageId: nil) }
                if let target { try store.setText(text, ofNote: target) }
            }
            for (n, t) in changedCaptions { try store.setText(t, ofNote: n) }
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
    let onDelete: (LogImage) -> Void
    @State private var page: Int?
    @State private var chrome = true

    init(images: [LogImage], start: Int, onDelete: @escaping (LogImage) -> Void) {
        self.images = images
        self.start = start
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
                HStack {
                    RoundIcon(icon: "xmark", label: "Schließen") { dismiss() }
                    Spacer()
                    if images.count > 1 { Text("\((page ?? start) + 1) / \(images.count)").font(.app(16, .semibold)).monospacedDigit().foregroundStyle(.white) }
                    Spacer()
                    RoundIcon(icon: "trash", label: "Bild löschen") {
                        let i = page ?? start
                        dismiss()
                        // Rückfrage erst zeigen, wenn die Ansicht zu ist
                        if images.indices.contains(i) { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { onDelete(images[i]) } }
                    }
                }
                .padding(.horizontal, 16).padding(.top, 8)
                .transition(.opacity)
            }
        }
        .statusBarHidden(!chrome)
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
