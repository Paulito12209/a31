import A31Core
import SwiftUI

/// Eigene Seite für die aufgehobenen Pläne.
struct PlansView: View {
    @Environment(AppModel.self) private var model
    @Environment(TabBarState.self) private var bar
    @State private var scanning = false
    @State private var before = 0
    @State private var viewing: PlanPhoto?
    @State private var scrolled = false
    @State private var pull = PullProgress()
    /// Namen eingeblendet. Die Wahl merkt sich das Modell, nach dem Verlassen der App braucht es wieder Face ID oder Code.
    @State private var revealed = false
    @State private var asking = false
    /// Abfrage abgebrochen: nicht von selbst noch einmal fragen
    @State private var declined = false
    @State private var notice: Notice?
    @Environment(\.scenePhase) private var phase

    private struct Notice {
        let title: String
        let text: String
    }

    /// Im App-Umschalter sind die Namen immer verdeckt.
    private var showNames: Bool { revealed && phase == .active }

    /// Namen waren zuletzt an und die Seite ist zu sehen: Wahl wiederherstellen
    private var shouldRestore: Bool {
        model.showsPlanNames && !revealed && bar.tab == .plans && phase == .active && !LockWindow.shared.isLocked
            && model.sharedImages == nil && model.incoming == nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PageHeader(before: "Schicht", serif: "pläne", compact: scrolled, line: scrolled, back: bar.layout.contains(.plans) ? nil : { bar.back() }, extra: eye, pull: pull)
                    PlanFeed(names: showNames, open: { viewing = $0 })
                    if model.photos.isEmpty { Button("Plan scannen", action: scan).buttonStyle(PrimaryButton()) }
                }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.top, PageHeader.top)
                .padding(.bottom, 28)
                .pullDamped()
            }
            .scrollIndicators(.never)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 12 } action: { _, new in scrolled = new }
            .tabScreen(.plans)
            .pullsSettings(pull)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .background(Theme.background.ignoresSafeArea())
        }
        .onAdd(.plans, perform: scan)
        .sheet(isPresented: $scanning) {
            ScanView { monday in
                // Ohne aufgehobenes Foto gäbe es hier nichts Neues zu sehen: Schichten auf der Startseite zeigen
                guard model.photos.count == before else { return }
                bar.showWeek = monday
                bar.select(.home)
            }
        }
        .fullScreenCover(item: $viewing) { PlanPhotoViewer(photo: $0, names: showNames) }
        .onChange(of: phase) { _, new in
            if new == .background {
                revealed = false
                declined = false
            }
        }
        .onChange(of: bar.tab) { _, new in if new != .plans { declined = false } }
        .onChange(of: shouldRestore, initial: true) { _, new in
            guard new, !declined, hasOriginals, LockWindow.deviceHasPasscode else { return }
            Task {
                // Kurz warten: beim Öffnen über das Teilen-Menü kommt gleich noch die Auswahl
                try? await Task.sleep(for: .milliseconds(400))
                if shouldRestore, !declined { reveal() }
            }
        }
        .alert(notice?.title ?? "", isPresented: $notice.isSet(), presenting: notice) { _ in
            Button("OK", role: .cancel) {}
        } message: { Text($0.text) }
    }

    private var eye: PageHeader.Extra? {
        guard !model.photos.isEmpty else { return nil }
        return .init(icon: revealed ? "eye" : "eye.slash", label: revealed ? "Namen verdecken" : "Namen einblenden", action: toggleNames)
    }

    /// Verdecken geht sofort, Einblenden nur mit Face ID oder Code.
    private func toggleNames() {
        if revealed {
            withAnimation(.snappy) { revealed = false }
            model.change { try $0.setShowsPlanNames(false) }
            return
        }
        guard hasOriginals else {
            notice = Notice(title: "Keine Namen gespeichert", text: "Diese Pläne wurden noch mit festem Balken gespeichert. Scanne sie neu, dann kannst du die Namen einblenden.")
            return
        }
        guard LockWindow.deviceHasPasscode else {
            notice = Notice(title: "iPhone-Code fehlt", text: "Richte in den iPhone-Einstellungen einen Code oder Face ID ein, um Namen einzublenden.")
            return
        }
        reveal()
    }

    private var hasOriginals: Bool { model.photos.contains { PlanOriginals.exists($0.file) } }

    private func reveal() {
        guard !asking else { return }
        asking = true
        Task {
            let ok = await LockWindow.shared.confirm("Namen im Schichtplan einblenden")
            asking = false
            declined = !ok
            guard ok else { return }
            withAnimation(.snappy) { revealed = true }
            if !model.showsPlanNames { model.change { try $0.setShowsPlanNames(true) } }
        }
    }

    private func scan() {
        before = model.photos.count
        scanning = true
    }
}

/// Aufgehobene Plan-Fotos, neueste Woche zuerst.
struct PlanFeed: View {
    @Environment(AppModel.self) private var model
    let names: Bool
    let open: (PlanPhoto) -> Void
    @State private var shownWeeks = 4
    @State private var deleting: PlanPhoto?

    private var weeks: [DateGroup<PlanPhoto>] { DateGroup.by(model.photos, key: \.weekStart) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if weeks.isEmpty {
                EmptyHint(icon: "photo.on.rectangle.angled", title: "Noch kein Plan", text: "Gescannte Pläne kannst du hier nachschauen. Alle Namen außer deinem sind verdeckt.").background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            }
            ForEach(weeks.prefix(shownWeeks)) { w in
                Text(Dates.weekLabel(w.id)).font(.app(15, .semibold)).foregroundStyle(Theme.muted).padding(.top, 4)
                ForEach(w.items) { p in
                    Button { open(p) } label: {
                        LocalImage(file: p.file, edge: 1000)
                            .aspectRatio(min(2.2, max(0.9, CGFloat(p.width) / CGFloat(p.height))), contentMode: .fit)
                            .overlay { if names { OpenPlan(file: p.file) } }
                            .overlay { OwnRowLines(photo: p) }
                            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                    }
                    .buttonStyle(PressableCard())
                    .contextMenu { Button("Löschen", systemImage: "trash", role: .destructive) { deleting = p } }
                    .accessibilityLabel("Schichtplan \(Dates.weekLabel(w.id))")
                }
            }
            if weeks.count > shownWeeks {
                Button("Ältere anzeigen") { withAnimation { shownWeeks += 4 } }.buttonStyle(SoftButton())
            }
        }
        .deleteAlert("Foto löschen?", item: $deleting, message: { _ in "Deine Schichten bleiben eingetragen." }, delete: model.deletePhoto)
    }
}

/// Foto ohne Balken, liegt über dem geschwärzten. Gibt es keins, bleibt der Balken zu sehen.
private struct OpenPlan: View {
    let file: String
    @State private var image: UIImage?

    var body: some View {
        Color.clear
            .overlay { if let image { Image(uiImage: image).resizable().aspectRatio(contentMode: .fill) } }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: file) { image = await PlanOriginals.load(file, edge: 1000) }
    }
}

/// Zwei blaue Linien über und unter der eigenen Zeile.
private struct OwnRowLines: View {
    let photo: PlanPhoto

    var body: some View {
        GeometryReader { g in
            if let row = photo.rowInFrame(width: g.size.width, height: g.size.height) {
                Theme.sky.opacity(0.07).frame(height: row.upperBound - row.lowerBound)
                    .overlay(alignment: .top) { line }
                    .overlay(alignment: .bottom) { line }
                    .offset(y: row.lowerBound)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var line: some View { Theme.sky.frame(height: 1.25) }
}

/// Plan groß ansehen, eigene Zeile hervorgehoben.
struct PlanPhotoViewer: View {
    let photo: PlanPhoto
    let names: Bool
    @State private var image: UIImage?
    @State private var original: UIImage?

    var body: some View {
        PhotoStage { touches in
            ZStack {
                if let image = (names ? original : nil) ?? image {
                    ZoomView(image: image, highlight: photo.row, fillHeight: true, touches: touches).id(ObjectIdentifier(image))
                } else {
                    ProgressView().tint(.white)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } title: {
            Text(Dates.weekLabel(photo.weekStart))
        } actions: {}
        .task(id: names) {
            original = names ? await PlanOriginals.load(photo.file, edge: 2000) : nil
            if image == nil { image = await ImageStore.load(photo.file, edge: 2000) }
        }
    }
}
