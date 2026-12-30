import A31Core
import PhotosUI
import SwiftUI

/// Schichtplan scannen: Foto → eigene Zeile → kurz prüfen → übernehmen.
struct ScanView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// Geteilte Bilder: gleich lesen, ohne Auswahl von Kamera oder Fotos
    var shared: [URL] = []
    /// Schon mit der Kamera aufgenommen: ebenfalls gleich lesen
    var photos: [Data] = []
    /// Montag der übernommenen Woche
    let onImported: (DayKey) -> Void

    private enum Step {
        case start
        case reading
        case person(Page, [GfosPlan.Person])
        case review(Page)
        case failed(String)
    }

    private typealias Page = PlanReader.Page

    private struct Draft: Identifiable {
        let id = UUID()
        var day: DayKey
        var slot: Slot
        var check: GfosPlan.Check
        var use = true
    }

    @State private var step = Step.start
    @State private var camera = false
    @State private var pick = false
    @State private var pickFile = false
    @State private var picked: [PhotosPickerItem] = []
    @State private var drafts: [Draft] = []
    @State private var warnings: [String] = []
    @State private var person: GfosPlan.Person?
    @State private var keepPhoto = true
    @State private var preview: UIImage?
    @State private var work: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .start: start
                case .reading: reading
                case .person(let page, let people): choose(page, people)
                case .review(let page): review(page)
                case .failed(let text): failed(text)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .sheetTitle("Plan scannen") { dismiss() }
        }
        .interactiveDismissDisabled(isBusy)
        .photosPicker(isPresented: $pick, selection: $picked, maxSelectionCount: 4, matching: .images)
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            read {
                var out: [Data] = []
                for i in items { if let d = try? await i.loadTransferable(type: Data.self) { out.append(d) } }
                return out
            }
        }
        .fileImporter(isPresented: $pickFile, allowedContentTypes: [.image, .pdf], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            read { await Task.detached { urls.prefix(4).flatMap(PlanFile.images) }.value }
        }
        .fullScreenCover(isPresented: $camera) {
            PlanCamera { pages in
                camera = false
                if !pages.isEmpty { read { pages } }
            }
        }
        .onAppear {
            guard work == nil else { return }
            if !photos.isEmpty {
                let pages = photos
                read { pages }
            } else if !shared.isEmpty {
                let urls = shared
                read { urls.compactMap { try? Data(contentsOf: $0) } }
            }
        }
        .onDisappear { work?.cancel() }
    }

    private var isBusy: Bool { if case .reading = step { return true } else { return false } }

    // MARK: Seiten

    private var sourceButtons: some View {
        VStack(spacing: 10) {
            if PlanCamera.isAvailable {
                Button { camera = true } label: { Label("Foto aufnehmen", systemImage: "camera") }.buttonStyle(PrimaryButton())
            }
            HStack(spacing: 10) {
                Button { pick = true } label: { Label("Aus Fotos", systemImage: "photo.on.rectangle") }.buttonStyle(SoftButton())
                Button { pickFile = true } label: { Label("Aus Dateien", systemImage: "folder") }.buttonStyle(SoftButton())
            }
            .lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    private var start: some View {
        ScrollView {
            VStack(spacing: 12) {
                VStack(spacing: 4) {
                    ScanningBear(color: model.mascot, centered: true).frame(height: 150).padding(.bottom, 12)
                    Text("Aushang fotografieren").font(.app(22, .bold, relativeTo: .title3))
                    Text("Gesucht wird „\(model.name ?? "")“").font(.app(15))
                }
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 20).padding(.vertical, 24)
                .frame(maxWidth: .infinity)
                .deco(150, Theme.decoOnTint, x: 46, y: -56)
                .background(Theme.tint)
                .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                .accessibilityElement(children: .combine)
                HStack(spacing: 12) {
                    tip("rectangle.dashed", "Ganzer Plan", "Tage oben, Namen links")
                    tip("light.max", "Gut lesbar", "Gerade und ohne Schatten")
                }
                .fixedSize(horizontal: false, vertical: true)
                Label("Bleibt auf deinem iPhone", systemImage: "lock")
                    .font(.app(14, relativeTo: .footnote)).foregroundStyle(Theme.muted).padding(.top, 4)
            }
            .padding(Theme.screenPadding)
        }
        .bottomBar { sourceButtons }
    }

    private func tip(_ icon: String, _ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Image(systemName: icon).font(.system(size: 17, weight: .medium))
                .frame(width: 40, height: 40).background(Theme.soft, in: Circle())
                .padding(.bottom, 8).accessibilityHidden(true)
            Text(title).font(.app(16, .bold)).foregroundStyle(Theme.text)
            Text(text).font(.app(14, relativeTo: .footnote)).foregroundStyle(Theme.muted)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.text)
        .card(padding: 16)
        .accessibilityElement(children: .combine)
    }

    private var reading: some View {
        VStack(spacing: 16) {
            ProgressView().controlSize(.large)
            Text("Plan wird gelesen …").font(.app(19, .bold)).foregroundStyle(Theme.text)
            Text("Das dauert ein paar Sekunden.").font(.app(15)).foregroundStyle(Theme.muted)
        }
    }

    private func failed(_ text: String) -> some View {
        ScrollView { EmptyHint(icon: "doc.questionmark", title: "Nicht erkannt", text: text).padding(.top, 40) }
            .bottomBar { sourceButtons }
    }

    private func choose(_ page: Page, _ people: [GfosPlan.Person]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                Text("Welche Zeile bist du?").font(.app(24, .bold, relativeTo: .title2)).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                Text("„\(model.name ?? "")“ war nicht eindeutig zu finden. Tippe deinen Namen an.").font(.app(16)).foregroundStyle(Theme.muted).padding(.bottom, 6)
                ForEach(people) { p in
                    Button { show(page, p) } label: {
                        HStack {
                            Text(p.name).font(.app(17, .medium)).foregroundStyle(Theme.text).multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.muted)
                        }
                        .card(radius: Theme.tileRadius, padding: 16)
                    }
                    .buttonStyle(PressableCard())
                }
            }
            .padding(Theme.screenPadding)
        }
    }

    // MARK: Prüfen

    private func review(_ page: Page) -> some View {
        let count = drafts.filter(\.use).count
        return ScrollView {
            VStack(alignment: .leading, spacing: Theme.gap) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Dates.weekLabel(page.scan.sheet.reading.weekStart)).font(.app(24, .bold, relativeTo: .title2)).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                    HStack {
                        Text("Zeile: \(person?.name ?? "")").font(.app(15)).foregroundStyle(Theme.muted)
                        Spacer()
                        Button("Andere Zeile") { withAnimation { step = .person(page, page.scan.sheet.reading.people) } }.font(.app(15, .semibold))
                    }
                    .frame(minHeight: 44)
                }
                if drafts.isEmpty {
                    EmptyHint(icon: "sun.max", title: "Keine Schichten in dieser Woche", text: "In deiner Zeile stehen keine Uhrzeiten.")
                }
                ForEach($drafts) { row($0) }
                ForEach(warnings, id: \.self) { w in
                    Label(w, systemImage: "exclamationmark.triangle").font(.app(15)).foregroundStyle(Theme.onWarn).card(Theme.warn, radius: Theme.tileRadius, padding: 14)
                }
                if let preview {
                    VStack(alignment: .leading, spacing: 12) {
                        Image(uiImage: preview).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)).accessibilityLabel("Plan, Namen der anderen verdeckt")
                        Toggle(isOn: $keepPhoto) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Foto aufheben").font(.app(16, .semibold)).foregroundStyle(Theme.text)
                                Text("Nur auf diesem iPhone. Alle Namen außer deinem sind verdeckt, mit dem Auge blendest du sie ein.").font(.app(14, relativeTo: .footnote)).foregroundStyle(Theme.muted)
                            }
                        }
                    }
                    .card(padding: 14)
                } else {
                    Text("Das Foto wird nicht aufgehoben, weil sich die Namen darauf nicht sicher verdecken lassen.").font(.app(14, relativeTo: .footnote)).foregroundStyle(Theme.muted)
                }
                if hasPlan(page) { Text("Ersetzt den bisherigen Plan dieser Woche. Was du selbst eingetragen hast, bleibt.").font(.app(14, relativeTo: .footnote)).foregroundStyle(Theme.muted) }
            }
            .padding(Theme.screenPadding)
        }
        .bottomBar {
            Button(count == 0 ? "Woche ohne Schichten übernehmen" : count == 1 ? "1 Schicht übernehmen" : "\(count) Schichten übernehmen") { save(page) }.buttonStyle(PrimaryButton())
        }
    }

    private func hasPlan(_ page: Page) -> Bool { Dates.week(of: page.scan.sheet.reading.weekStart).contains { d in (model.shiftsByDay[d] ?? []).contains { $0.own == nil } } }

    private func row(_ d: Binding<Draft>) -> some View {
        let draft = d.wrappedValue
        return VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: d.use.animation(.snappy)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Dates.shortDay(draft.day)).font(.app(15, .medium)).foregroundStyle(Theme.muted)
                    Text(draft.slot.range).font(.app(22, .bold)).monospacedDigit().foregroundStyle(Theme.text).opacity(draft.use ? 1 : 0.4)
                }
            }
            if draft.use, draft.check == .unsure {
                Text("Bitte mit dem Plan vergleichen.").font(.app(14, .medium, relativeTo: .footnote)).foregroundStyle(Theme.onWarn)
                    .padding(.horizontal, 12).padding(.vertical, 6).background(Theme.warn, in: Capsule())
                TimeField(title: "Beginn", time: d.slot.start)
                TimeField(title: "Ende", time: d.slot.end)
            }
        }
        .card(radius: Theme.tileRadius, padding: 16)
    }

    // MARK: Ablauf

    private func read(_ load: @escaping () async -> [Data]) {
        work?.cancel()
        withAnimation { step = .reading }
        let name = model.name ?? ""
        let today = model.today
        work = Task {
            var firstPage: Page?
            var ambiguous: (Page, [GfosPlan.Person])?
            var reason = GfosPlan.Failure.notAPlan
            // Mehrere Blätter: das mit dem eigenen Namen gewinnt
            for data in await load() {
                let result = await PlanReader.open(data, today: today)
                if Task.isCancelled { return }
                guard let result else { continue }
                switch result {
                case .failure(let e):
                    reason = e.failure
                case .success(let page):
                    firstPage = firstPage ?? page
                    switch page.scan.sheet.match(name: name) {
                    case .one(let p):
                        show(page, p)
                        return
                    case .several(let list):
                        ambiguous = ambiguous ?? (page, list)
                    case .none:
                        break
                    }
                }
            }
            if Task.isCancelled { return }
            withAnimation {
                if let (page, list) = ambiguous {
                    step = .person(page, list)
                } else if let page = firstPage, !page.scan.sheet.reading.people.isEmpty {
                    step = .person(page, page.scan.sheet.reading.people)
                } else {
                    step = .failed(reason == .noDate
                        ? "Der Plan ist da, aber die Woche war nicht zu lesen. Bitte so fotografieren, dass die Tage mit Datum oben gut zu sehen sind."
                        : "Auf dem Bild war kein Wochenplan zu erkennen. Bitte den ganzen Plan aufnehmen: Tage oben, Namen links, gerade und hell.")
                }
            }
        }
    }

    private func show(_ page: Page, _ p: GfosPlan.Person) {
        let row = page.scan.sheet.shifts(of: p)
        person = p
        drafts = row.shifts.map { Draft(day: $0.date, slot: $0.slot, check: $0.check) }
        warnings = row.warnings
        preview = page.scan.layout.flatMap { PlanMasker.render(page.image, crop: $0.crop, masks: $0.masks(showing: p.row), maxEdge: 1800) }.map { UIImage(cgImage: $0) }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation { step = .review(page) }
    }

    private func save(_ page: Page) {
        let monday = page.scan.sheet.reading.weekStart
        let found = drafts.filter(\.use).map { GfosPlan.FoundShift(date: $0.day, slot: $0.slot, hours: nil, check: .ok) }
        var photo: PlanPhoto?
        if keepPhoto, let layout = page.scan.layout, let cg = preview?.cgImage {
            let file = "plan-\(Store.newId()).jpg"
            try? FileManager.default.createDirectory(at: Files.images, withIntermediateDirectories: true)
            if ImageStore.writeJPEG(cg, to: ImageStore.url(file), quality: 0.7) {
                // Gleicher Zuschnitt ohne Balken, sichtbar erst nach Face ID oder Code
                if let open = PlanMasker.render(page.image, crop: layout.crop, masks: [], maxEdge: 1800) { PlanOriginals.save(open, as: file) }
                photo = PlanPhoto(id: Store.newId(), weekStart: monday, file: file, width: cg.width, height: cg.height, createdAt: Date(), maskRight: layout.masks.first?.w, row: person.flatMap { layout.marker(row: $0.row, width: cg.width, height: cg.height) })
            }
        }
        let saved: Void? = model.change { store in
            try store.importWeek(monday, shifts: found)
            if let photo { try store.addPlanPhoto(photo) }
        }
        guard saved != nil else {
            if let photo { ImageStore.delete([photo.file]) }
            return
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onImported(monday)
        dismiss()
        Task { if await ReminderCenter.shared.askIfNeeded() { model.refresh() } }
    }
}
