import A31Core
import PhotosUI
import SwiftUI

struct LogbookView: View {
    enum Filter: String, CaseIterable, Identifiable {
        case all = "Alle", images = "Mit Bild", text = "Nur Text"
        var id: String { rawValue }
        func matches(_ e: LogSummary) -> Bool { self == .all || (self == .images) == !e.images.isEmpty }
    }

    @Environment(AppModel.self) private var model
    @Environment(TabBarState.self) private var bar
    @State private var path: [String] = []
    @State private var query = ""
    @State private var pages = PageSwipe(Filter.allCases)
    @State private var position = ScrollPosition(edge: .top)
    @State private var oldestFirst = false
    /// Eintrag, der gerade ein Foto bekommt
    @State private var photoTarget: String?
    @State private var camera = false
    @State private var pickPhotos = false
    @State private var picked: [PhotosPickerItem] = []
    /// Einträge, deren Bilder noch geladen werden
    @State private var loading: Set<String> = []
    /// Suchfeld offen statt nur der Lupe
    @State private var searching = false
    @State private var sorting = false
    @FocusState private var typing: Bool
    /// Filter kleben oben, darüber steht die kleine Überschrift
    @State private var stuck = false
    @State private var pull = PullProgress()
    /// Sichtbare Höhe über der Leiste, für das leere Logbuch
    @State private var screenful: CGFloat = 0
    private static let emptyBottom: CGFloat = 32

    /// Oberkante der Liste, wenn Kopfzeile und Filter oben stehen
    private static let listTop: CGFloat = PageHeader.bottom + 44 + 12

    private func visible(_ filter: Filter) -> [LogSummary] {
        let words = query.split(separator: " ")
        return model.entries.filter { e in
            !e.isEmpty && filter.matches(e) && words.allSatisfy { e.title.localizedStandardContains($0) || e.preview.localizedStandardContains($0) }
        }
    }

    private func groups(_ visible: [LogSummary]) -> [DateGroup<LogSummary>] {
        DateGroup.by(oldestFirst ? visible.reversed() : visible, oldestFirst: oldestFirst) { Dates.dayKey($0.createdAt) }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    PageHeader(before: "Log", serif: "buch", compact: stuck, back: bar.layout.contains(.log) ? nil : { bar.back() }, pull: pull)
                    if hasEntries { stickyFilters.padding(.top, Theme.gap).zIndex(1) }
                    if hasEntries { SwipePages(swipe: pages, top: Self.listTop, content: list).padding(.top, 12) } else { empty }
                }
                .frame(minHeight: hasEntries ? nil : max(0, screenful - PageHeader.top - Self.emptyBottom), alignment: .top)
                .padding(.horizontal, Theme.screenPadding)
                .padding(.top, PageHeader.top)
                .padding(.bottom, hasEntries ? 80 : Self.emptyBottom) // Platz für die Knöpfe über der Leiste
                .pullDamped()
            }
            .scrollIndicators(.never)
            .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.height } action: { _, new in screenful = new }
            .scrollDismissesKeyboard(.immediately)
            .tabScreen(.log, collapses: true, position: $position, atTop: reset)
            .pullsSettings(pull)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .background(Theme.background.ignoresSafeArea())
            .swipesPages(pages)
            .overlay(alignment: .bottom) { if hasEntries { tools } }
            .overlay(alignment: .bottom) { if hasEntries, searching { searchRow.transition(.opacity) } }
            .navigationDestination(for: String.self) { NoteView(entryId: $0).id($0) }
        }
        .bottomPanel("Reihenfolge", isPresented: $sorting) {
            ChoiceList(selection: $oldestFirst, options: [(false, "Neueste zuerst"), (true, "Älteste zuerst")]) { sorting = false }
        }
        .onChange(of: sorting) { _, new in bar.panelOpen = new }
        .onAdd(.log, perform: create)
        .onAppear {
            // Neuer Filter beginnt oben, Kopfzeile und Filter bleiben dabei stehen
            pages.onLifted = { position.scrollTo(y: PageHeader.top + 44 + Theme.gap - PageHeader.bottom) }
        }
        .onChange(of: bar.showEntry, initial: true) { _, id in
            guard let id else { return }
            bar.showEntry = nil
            sorting = false
            path = [id]
        }
        .onChange(of: path) { _, new in
            bar.covered = !new.isEmpty
            bar.collapsed = false
        }
        .onChange(of: bar.tab) { _, new in
            if new != .log {
                sorting = false
                // Mediathek und Kamera brauchen einen Moment, sie sollen nicht über der nächsten Seite aufgehen
                pickPhotos = false
                camera = false
            }
            if new != .log, query.isEmpty { closeSearch() }
        }
        .onChange(of: typing) { _, new in
            // Tastatur weg und nichts gesucht: wieder nur die Lupe
            if !new, searching, query.isEmpty { closeSearch() }
        }
        .photosPicker(isPresented: $pickPhotos, selection: $picked, maxSelectionCount: 10, matching: .images)
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            addPhotos { await model.addImages(items, to: $0) }
        }
        .fullScreenCover(isPresented: $camera) {
            CameraView { data in
                camera = false
                if let data { addPhotos { await model.addImages([data], to: $0) } }
            }
            .ignoresSafeArea()
        }
    }

    // MARK: Foto direkt aus der Liste

    private func takePhoto(_ entry: LogSummary) {
        guard CameraView.isAvailable else { return choosePhotos(entry) }
        photoTarget = entry.id
        camera = true
    }

    private func choosePhotos(_ entry: LogSummary) {
        photoTarget = entry.id
        pickPhotos = true
    }

    private func addPhotos(_ add: @escaping (String) async -> Void) {
        guard let id = photoTarget else { return }
        loading.insert(id)
        Task {
            await add(id)
            withAnimation { _ = loading.remove(id) }
        }
    }

    private func actions(_ entry: LogSummary) -> [PanelAction] {
        [
            PanelAction(title: "Foto aufnehmen", icon: "camera") { takePhoto(entry) },
            PanelAction(title: "Aus Fotos hinzufügen", icon: "photo.on.rectangle") { choosePhotos(entry) },
            .delete(asking: .deleteEntry(hasImages: !entry.images.isEmpty) { model.deleteEntry(entry.id) }),
        ]
    }

    private var hasEntries: Bool { model.entries.contains { !$0.isEmpty } }

    // MARK: Kopf

    /// Über der Leiste: flache Pille „Suchen“ wie auf dem Home-Bildschirm, daneben die Reihenfolge.
    /// Steht fest, auch wenn die Tastatur kommt oder geht, und wird beim Suchen nur ausgeblendet.
    private var tools: some View {
        HStack(spacing: 8) {
            Button(action: openSearch) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .semibold))
                    Text("Suchen").font(.app(16, .medium)).lineLimit(1).fixedSize()
                }
                .padding(.horizontal, 16)
                .modifier(SmallTool())
            }
            .accessibilityLabel("Suchen")
            sortButton(size: 40, icon: 15)
        }
        // Reiter weggeklappt: auf einer Höhe mit dem Knopf rechts, sonst über der Leiste
        .padding(.bottom, bar.collapsed ? bar.compactCenter - Self.toolRow / 2 : bar.space + 8)
        .animation(.smooth(duration: 0.3), value: bar.collapsed)
        .opacity(searching ? 0 : 1)
        .allowsHitTesting(!searching)
        .accessibilityHidden(searching)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }

    /// Eigene Zeile beim Suchen, steht beim Tippen direkt über der Tastatur und bewegt sich nur als Ganzes.
    private var searchRow: some View {
        HStack(spacing: 8) {
            searchField
            sortButton(size: Self.fieldHeight, icon: 17)
        }
        .padding(.horizontal, Theme.screenPadding)
        // Reiter weggeklappt: links neben dem Knopf
        .padding(.trailing, !typing && bar.collapsed ? FloatingTabBar.compactButton + 8 : 0)
        .padding(.bottom, typing ? 10 : bar.collapsed ? bar.compactCenter - Self.fieldHeight / 2 : bar.space + 8)
        .geometryGroup()
        .animation(.smooth(duration: 0.3), value: bar.collapsed)
    }

    /// Flach zu sehen, aber mit voller Tippfläche.
    private struct SmallTool: ViewModifier {
        var size: CGFloat = 40

        func body(content: Content) -> some View {
            content.foregroundStyle(Theme.text).dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .frame(minWidth: size).frame(height: size).modifier(FloatingTool())
                .frame(minHeight: LogbookView.toolRow).contentShape(Rectangle())
        }
    }

    private struct FloatingTool: ViewModifier {
        func body(content: Content) -> some View {
            content.background(Theme.surface, in: Capsule())
                .overlay { Capsule().strokeBorder(Theme.border, lineWidth: 1.5).allowsHitTesting(false) }
                .contentShape(Capsule())
                .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
        }
    }

    /// Tippfläche von „Suchen“ und „Sortieren“
    fileprivate static let toolRow: CGFloat = 44
    /// Suchfeld und Sortieren daneben sind beim Suchen gleich hoch
    private static let fieldHeight: CGFloat = 46

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.muted).accessibilityHidden(true)
            TextField("Notiz suchen", text: $query).font(.app(17)).dynamicTypeSize(...DynamicTypeSize.xxLarge).foregroundStyle(Theme.text).focused($typing).submitLabel(.search).autocorrectionDisabled()
            Button(action: closeSearch) { Image(systemName: "xmark.circle.fill").font(.system(size: 18)).foregroundStyle(Theme.muted).frame(width: 44, height: 44) }
                .accessibilityLabel("Suche schließen")
        }
        .padding(.leading, 14)
        .frame(height: Self.fieldHeight)
        .modifier(FloatingTool())
        .onAppear { typing = true }
    }

    private func openSearch() { withAnimation(.easeOut(duration: 0.2)) { searching = true } }

    /// Erst das Feld ausblenden, dann die Tastatur: so rutscht nichts mit ihr herunter.
    private func closeSearch() {
        withAnimation(.easeOut(duration: 0.15)) {
            query = ""
            searching = false
        } completion: {
            typing = false
        }
    }

    /// Filter, die beim Scrollen unter der Kopfzeile stehen bleiben, mit klarer Kante nach unten.
    private var stickyFilters: some View {
        filters
            .background { HeaderBackdrop(above: 0, below: 10, line: stuck) }
            .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).minY <= PageHeader.bottom } action: { stuck = $0 }
            .sticky(at: PageHeader.bottom)
    }

    private func sortButton(size: CGFloat, icon: CGFloat) -> some View {
        Button {
            typing = false
            sorting = true
        } label: {
            Image(systemName: "arrow.up.arrow.down").font(.system(size: icon, weight: .semibold)).modifier(SmallTool(size: size))
        }
        .accessibilityLabel("Sortieren")
        .accessibilityValue(oldestFirst ? "Älteste zuerst" : "Neueste zuerst")
    }

    // MARK: Einträge

    /// Knopf unten in Daumennähe, der Hinweis mittig im Platz darüber
    private var empty: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            EmptyHint(icon: "book.closed", title: "Dein Logbuch ist leer", text: "Notizen, Checklisten und Fotos, nur für dich auf diesem iPhone.")
            Spacer(minLength: 0)
            Button("Ersten Eintrag schreiben", action: create).buttonStyle(PrimaryButton())
        }
    }

    private func list(_ filter: Filter) -> some View {
        let visible = visible(filter)
        return LazyVStack(alignment: .leading, spacing: 12) {
            if visible.isEmpty {
                EmptyHint(icon: "magnifyingglass", title: "Nichts gefunden", text: "Andere Suche oder anderer Filter?")
            }
            ForEach(groups(visible)) { g in
                WaveHeading(title: Dates.dayHeading(g.id)).padding(.top, 10)
                ForEach(g.items) { entry in
                    LogCard(entry: entry, loading: loading.contains(entry.id), camera: { takePhoto(entry) }, library: { choosePhotos(entry) })
                        .holdPanel(entry.title.isEmpty ? "Eintrag" : entry.title) { actions(entry) }
                }
            }
        }
    }

    private var filters: some View {
        ScrollViewReader { proxy in
            filterRow.onChange(of: pages.selection) { _, new in withAnimation(.smooth) { proxy.scrollTo(new) } }
        }
    }

    private var filterRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Filter.allCases) { f in
                    Chip(title: f.rawValue, count: model.entries.filter { !$0.isEmpty && f.matches($0) }.count, selected: pages.selection == f) { pages.select(f) }.id(f)
                }
            }
            .animation(.snappy, value: pages.selection)
        }
        .scrollIndicators(.hidden)
    }

    /// Reiter in der Leiste noch einmal angetippt, die Liste steht schon oben: Suche zu, wieder alle Einträge.
    private func reset() {
        if searching { closeSearch() }
        pages.select(.all)
    }

    private func create() {
        if let id = model.change({ try $0.createLogEntry() }) { path = [id] } // ersetzt einen noch offenen Eintrag
    }
}

/// Links das Bild oder die Kachel zum Hinzufügen, rechts der Text. Der Text öffnet den Eintrag, das Bild auch.
private struct LogCard: View {
    let entry: LogSummary
    let loading: Bool
    let camera: () -> Void
    let library: () -> Void

    var body: some View {
        Group {
            if let first = entry.images.first {
                link { image(first); text }.padding(14)
            } else {
                HStack(spacing: 0) {
                    PhotoTile(loading: loading, camera: camera, library: library).padding(.leading, 14).padding(.vertical, 14)
                    link { text }.padding(.trailing, 14)
                }
            }
        }
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private func link<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        NavigationLink(value: entry.id) {
            HStack(spacing: 14, content: content)
                .padding(.leading, entry.images.isEmpty ? 14 : 0)
                .frame(maxWidth: .infinity, minHeight: PhotoTile.size.height, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableCard())
        .accessibilityElement(children: .combine)
        .accessibilityValue(entry.images.isEmpty ? "" : entry.images.count == 1 ? "1 Bild" : "\(entry.images.count) Bilder")
    }

    private func image(_ first: LogImage) -> some View {
        LocalImage(file: first.file, edge: 400)
            .frame(width: PhotoTile.size.width, height: PhotoTile.size.height)
            .clipShape(RoundedRectangle(cornerRadius: PhotoTile.radius, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                if entry.images.count > 1 {
                    Label("\(entry.images.count)", systemImage: "photo.on.rectangle").font(.app(12, .semibold, relativeTo: .caption))
                        .foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 4).background(.black.opacity(0.55), in: Capsule()).padding(5)
                }
            }
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(entry.title.isEmpty ? (entry.preview.isEmpty ? "Ohne Text" : "Notiz") : entry.title).font(.app(18, .bold)).foregroundStyle(Theme.text).lineLimit(2)
            if !entry.preview.isEmpty { Text(entry.preview).font(.app(15)).foregroundStyle(Theme.muted).lineLimit(3) }
            // Mit Uhr und in der Akzentfarbe, damit sie nicht wie eine weitere Zeile Text aussieht
            HStack(spacing: 4) {
                Image(systemName: "clock").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
                Text("\(Dates.time(entry.createdAt)) Uhr").font(.app(13, .semibold, relativeTo: .caption))
            }
            .foregroundStyle(Theme.highlight).padding(.top, 3)
        }
        .multilineTextAlignment(.leading)
    }
}

/// Noch kein Bild: oben die Kamera, darunter „Fotos“. So groß wie ein Bild in der Liste.
private struct PhotoTile: View {
    static let size = CGSize(width: 96, height: 112)
    static let radius: CGFloat = 14
    let loading: Bool
    let camera: () -> Void
    let library: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Button(action: camera) {
                Image(systemName: "camera").font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.onPrimary)
                    .frame(width: 44, height: 44).background(Theme.primary, in: Circle())
                    .padding(.top, 14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
            }
            .accessibilityLabel("Foto aufnehmen")
            Button(action: library) {
                Text("Fotos").font(.app(13, .medium, relativeTo: .caption)).underline().foregroundStyle(Theme.muted)
                    .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Bild aus Fotos hinzufügen")
        }
        .buttonStyle(PressableCard())
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .opacity(loading ? 0 : 1)
        .disabled(loading)
        .overlay { if loading { ProgressView() } }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Theme.well, in: RoundedRectangle(cornerRadius: Self.radius, style: .continuous))
    }
}
