import A31Core
import SwiftUI

/// Bilder, die aus WhatsApp, Fotos oder „Dateien“ an A31 geteilt wurden. Kurzlebige Kopien, danach gelöscht.
struct SharedImages: Identifiable {
    let id = UUID()
    var urls: [URL]
}

/// Auswahl nach dem Teilen: als Plan scannen oder als Eintrag ins Logbuch.
struct SharedImageView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let images: SharedImages
    /// Montag der übernommenen Woche
    let onScanned: (DayKey) -> Void
    /// Neuer Eintrag im Logbuch
    let onEntry: (String) -> Void

    private enum Step {
        case choose, scan, preparing
        /// Fertige Bilder; bei mindestens einem ließen sich die Namen nicht verdecken
        case uncovered([Data])
    }

    @State private var step = Step.choose
    @State private var preview: UIImage?
    @State private var work: Task<Void, Never>?

    private var many: Bool { images.urls.count > 1 }
    private var isBusy: Bool { if case .preparing = step { return true } else { return false } }

    var body: some View {
        Group {
            if case .scan = step {
                ScanView(shared: images.urls, onImported: onScanned)
            } else {
                NavigationStack {
                    content
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .sheetTitle(many ? "\(images.urls.count) Bilder" : "Bild") { dismiss() }
                }
            }
        }
        .interactiveDismissDisabled(isBusy)
        .onDisappear {
            work?.cancel()
            for url in images.urls { try? FileManager.default.removeItem(at: url) }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .choose, .scan: choose
        case .preparing:
            VStack(spacing: 16) {
                ProgressView().controlSize(.large)
                Text("Eintrag wird vorbereitet …").font(.app(19, .bold)).foregroundStyle(Theme.text)
                Text("Das dauert ein paar Sekunden.").font(.app(15)).foregroundStyle(Theme.muted)
            }
        case .uncovered(let data):
            ScrollView {
                EmptyHint(icon: "eye", title: "Namen nicht verdeckt", text: "A31 konnte die Namen auf dem Bild nicht sicher verdecken. Im Logbuch wären sie sichtbar.").padding(.top, 40)
            }
            .scrollIndicators(.never)
            .bottomBar {
                Button("Trotzdem ins Logbuch") { finish(data) }.buttonStyle(PrimaryButton())
                Button("Zurück") { withAnimation { step = .choose } }.buttonStyle(SoftButton())
            }
        }
    }

    private var choose: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.gap) {
                Text("Was möchtest du damit machen?").font(.app(24, .bold, relativeTo: .title2)).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                if let preview {
                    Image(uiImage: preview).resizable().scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous))
                        .frame(maxWidth: .infinity, maxHeight: 380)
                        .accessibilityLabel("Geteiltes Bild")
                }
                if model.showsPlanNames {
                    Label("Im Logbuch bleiben Namen sichtbar.", systemImage: "eye").font(.app(15)).foregroundStyle(Theme.muted)
                }
            }
            .padding(Theme.screenPadding)
        }
        .scrollIndicators(.never)
        .bottomBar {
            Button { withAnimation { step = .scan } } label: { Label("Als Plan scannen", systemImage: "camera.viewfinder") }.buttonStyle(PrimaryButton())
            Button(action: toLogbook) { Label("Ins Logbuch", systemImage: "book.closed") }.buttonStyle(SoftButton())
        }
        .task {
            guard preview == nil, let url = images.urls.first else { return }
            let image = await Task.detached { (try? Data(contentsOf: url)).flatMap { ImageStore.decode($0, maxEdge: 1400) } }.value
            preview = image.map { UIImage(cgImage: $0) }
        }
    }

    /// Sind die Namen ausgeschaltet, werden sie auf Plänen auch im Logbuch verdeckt.
    private func toLogbook() {
        let cover = !model.showsPlanNames
        let name = model.name ?? "", today = model.today
        withAnimation { step = .preparing }
        work = Task {
            var out: [Data] = []
            var open = false
            for url in images.urls {
                guard let data = try? Data(contentsOf: url) else { continue }
                guard cover else {
                    out.append(data)
                    continue
                }
                switch await PlanReader.cover(data, name: name, today: today) {
                case .noPlan: out.append(data)
                case .covered(let safe): out.append(safe)
                case .unsafe:
                    out.append(data)
                    open = true
                }
                if Task.isCancelled { return }
            }
            if Task.isCancelled { return }
            if open { withAnimation { step = .uncovered(out) } } else { finish(out) }
        }
    }

    private func finish(_ data: [Data]) {
        withAnimation { step = .preparing }
        work = Task {
            guard let id = model.change({ try $0.createLogEntry() }) else { return dismiss() }
            await model.addImages(data, to: id)
            if (try? model.store?.logEntry(id))?.images.isEmpty ?? true {
                model.deleteEntry(id)
                if model.problem == nil { model.problem = "Das Bild konnte nicht gelesen werden." }
            } else if !Task.isCancelled { // sonst wurde das Blatt schon geschlossen, dann nicht mehr hinspringen
                onEntry(id)
            }
            dismiss()
        }
    }
}
