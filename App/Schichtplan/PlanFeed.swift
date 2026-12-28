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
    /// Namen eingeblendet; beim Verlassen der Seite oder App wieder aus
    @State private var revealed = false
    @State private var notice: Notice?
    @Environment(\.scenePhase) private var phase

    private struct Notice {
        let title: String
        let text: String
    }

    /// Im App-Umschalter sind die Namen immer verdeckt.
    private var showNames: Bool { revealed && phase == .active }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PageHeader(before: "Schicht", serif: "pläne", actionLabel: "Plan scannen", compact: scrolled, line: scrolled, back: bar.layout.contains(.plans) ? nil : { bar.back() }, extra: eye, action: scan)
                    PlanFeed(names: showNames, open: { viewing = $0 })
                    if model.photos.isEmpty { Button("Plan scannen", action: scan).buttonStyle(PrimaryButton()) }
                }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.top, PageHeader.top)
                .padding(.bottom, 28)
            }
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 12 } action: { _, new in scrolled = new }
            .tabScreen(.plans)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .background(Theme.background.ignoresSafeArea())
        }
        .sheet(isPresented: $scanning) {
            ScanView { monday in
                // Ohne aufgehobenes Foto gäbe es hier nichts Neues zu sehen: Schichten auf der Startseite zeigen
                guard model.photos.count == before else { return }
                bar.showWeek = monday
                bar.select(.home)
            }
        }
        .fullScreenCover(item: $viewing) { PlanPhotoViewer(photo: $0, names: showNames) }
        .onChange(of: phase) { _, new in if new == .background { revealed = false } }
        .onChange(of: bar.tab) { _, new in if new != .plans { revealed = false } }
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
            return
        }
        guard model.photos.contains(where: { PlanOriginals.exists($0.file) }) else {
            notice = Notice(title: "Keine Namen gespeichert", text: "Diese Pläne wurden noch mit festem Balken gespeichert. Scanne sie neu, dann kannst du die Namen einblenden.")
            return
        }
        guard LockWindow.deviceHasPasscode else {
            notice = Notice(title: "iPhone-Code fehlt", text: "Richte in den iPhone-Einstellungen einen Code oder Face ID ein, um Namen einzublenden.")
            return
        }
        Task {
            if await LockWindow.shared.confirm("Namen im Schichtplan einblenden") { withAnimation(.snappy) { revealed = true } }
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
                EmptyHint(icon: "photo.on.rectangle.angled", title: "Noch kein Plan", text: "Gescannte Pläne kannst du hier nachschauen. Namen sind verdeckt.").background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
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
    @Environment(\.dismiss) private var dismiss
    let photo: PlanPhoto
    let names: Bool
    @State private var image: UIImage?
    @State private var original: UIImage?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let image = (names ? original : nil) ?? image { ZoomView(image: image, highlight: photo.row, fillHeight: true).id(ObjectIdentifier(image)).ignoresSafeArea() } else { ProgressView().tint(.white) }
        }
        .overlay(alignment: .top) {
            HStack {
                RoundIcon(icon: "xmark", label: "Schließen") { dismiss() }
                Spacer()
                Text(Dates.weekLabel(photo.weekStart)).font(.app(16, .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 14).frame(minHeight: 40).background(.black.opacity(0.5), in: Capsule())
            }
            .padding(.horizontal, 16).padding(.top, 8)
        }
        .task(id: names) {
            original = names ? await PlanOriginals.load(photo.file, edge: 2000) : nil
            if image == nil { image = await ImageStore.load(photo.file, edge: 2000) }
        }
    }
}
