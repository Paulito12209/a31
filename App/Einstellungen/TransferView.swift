import A31Core
import SwiftUI
import UniformTypeIdentifiers

/// Umzug: alles in eine Datei packen, teilen und auf dem anderen iPhone mit A31 öffnen.
struct TransferView: View {
    @Environment(AppModel.self) private var model
    @State private var withImages = true
    @State private var busy = false
    @State private var share: SharedFile?
    @State private var pick = false

    private var hasImages: Bool { !model.photos.isEmpty || model.entries.contains { !$0.images.isEmpty } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.gap) {
                SectionHeader(title: "Vom alten iPhone senden")
                VStack(alignment: .leading, spacing: 14) {
                    step(1, "„Datei erstellen und teilen“ antippen, dann z. B. WhatsApp (an dich selbst), AirDrop oder „In Dateien sichern“.")
                    step(2, "Auf dem neuen iPhone A31 installieren. Danach die Datei öffnen, auf Teilen tippen und A31 wählen.")
                    step(3, "A31 zeigt, was in der Datei steckt, und fragt vor dem Übernehmen.")
                    if hasImages {
                        Divider()
                        Toggle("Bilder mitnehmen", isOn: $withImages).font(.app(16, .medium)).foregroundStyle(Theme.text)
                    }
                }
                .card()
                Label("Die Datei enthält alle deine Daten und ist nicht verschlüsselt. Sende sie nur an dich und lösche sie danach.", systemImage: "exclamationmark.shield")
                    .font(.app(15)).foregroundStyle(Theme.onWarn).card(Theme.warn, radius: Theme.tileRadius, padding: 14)
                Button(action: create) {
                    if busy { ProgressView().tint(Theme.onPrimary) } else { Label("Datei erstellen und teilen", systemImage: "square.and.arrow.up") }
                }
                .buttonStyle(PrimaryButton())
                .disabled(busy)

                SectionHeader(title: "Auf diesem iPhone empfangen").padding(.top, 14)
                Text("Taucht A31 beim Teilen nicht auf? Sichere die Datei in der App „Dateien“ und wähle sie hier aus.").font(.app(15)).foregroundStyle(Theme.muted)
                Button { pick = true } label: { Label("Datei auswählen", systemImage: "folder") }.buttonStyle(SoftButton())
            }
            .padding(Theme.screenPadding)
        }
        .scrollIndicators(.never)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Übertragen")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $share) { ShareSheet(url: $0.url).presentationDetents([.medium, .large]) }
        .fileImporter(isPresented: $pick, allowedContentTypes: [.a31Backup, .data]) { result in
            if case .success(let url) = result { model.receive(url) }
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)").font(.app(15, .bold)).foregroundStyle(Theme.onPrimary).frame(width: 28, height: 28).background(Theme.primary, in: Circle())
            Text(text).font(.app(16)).foregroundStyle(Theme.text)
        }
        .accessibilityElement(children: .combine)
    }

    private func create() {
        guard let store = model.store else { return }
        busy = true
        let images = withImages
        let url = Files.temporary("A31-Daten-\(model.today).\(Backup.fileExtension)")
        Task {
            let failure = await Task.detached(priority: .userInitiated) { () -> String? in
                do {
                    try Backup.write(store, images: Files.images, to: url, withImages: images)
                    return nil
                } catch {
                    return (error as? BackupError)?.message ?? "Die Datei konnte nicht erstellt werden. Ist noch genug Speicher frei?"
                }
            }.value
            busy = false
            if let failure { model.problem = failure } else { share = SharedFile(url: url) }
        }
    }
}

/// Rückfrage und Ergebnis, wenn eine Umzugsdatei geöffnet wurde.
struct ImportView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let file: SharedFile

    private enum Step {
        case checking, running
        case ask(Backup.Info)
        case done(Backup.ImportResult)
        case failed(String)
    }

    @State private var step = Step.checking

    private var busy: Bool {
        switch step {
        case .checking, .running: return true
        default: return false
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView { content.padding(Theme.screenPadding) }.scrollIndicators(.never)
                .sheetTitle("Daten übernehmen", cancel: "Schließen") { dismiss() }
                .bottomBar {
                    switch step {
                    case .ask: Button("Übernehmen", action: run).buttonStyle(PrimaryButton())
                    case .done, .failed: Button("Fertig") { dismiss() }.buttonStyle(PrimaryButton())
                    default: EmptyView()
                    }
                }
        }
        .interactiveDismissDisabled(busy)
        .task { await check() }
        .onDisappear { try? FileManager.default.removeItem(at: file.url) }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .checking, .running:
            VStack(spacing: 14) {
                ProgressView().controlSize(.large)
                Text(isRunning ? "Wird übernommen …" : "Datei wird geprüft …").font(.app(17, .medium)).foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity).padding(.top, 60)
        case .ask(let info):
            VStack(alignment: .leading, spacing: Theme.gap) {
                OnboardingArt(scene: .transfer).frame(height: 90)
                Text(info.name.map { "Daten von \($0)" } ?? "Daten aus A31").font(.app(24, .bold, relativeTo: .title2)).foregroundStyle(Theme.text)
                if let d = info.createdAt { Text("Erstellt am \(Dates.shortDateTime(d)) Uhr").font(.app(15)).foregroundStyle(Theme.muted) }
                VStack(spacing: 0) {
                    count("calendar", "Schichten", info.shifts)
                    Divider()
                    count("clock", "Zeit-Einträge", info.timeEvents)
                    Divider()
                    count("book.closed", "Logbuch-Einträge", info.logEntries)
                    Divider()
                    count("photo", "Bilder", info.images)
                }
                .card()
                Text("Deine Daten bleiben erhalten. A31 führt doppelte Einträge zusammen und behält die neuere Version.").font(.app(15)).foregroundStyle(Theme.muted)
            }
        case .done(let r):
            EmptyHint(icon: "checkmark.circle", title: r.isEmpty ? "Alles schon da" : "Übernommen", text: r.isEmpty ? "In der Datei war nichts Neues." : "\(r.shifts) Schichten, \(r.timeEvents) Zeit-Einträge, \(r.logEntries) Logbuch-Einträge und \(r.images) Bilder. Die Datei kannst du jetzt löschen.")
        case .failed(let text):
            EmptyHint(icon: "exclamationmark.triangle", title: "Nicht übernommen", text: text + " Auf diesem iPhone wurde nichts verändert.")
        }
    }

    private var isRunning: Bool { if case .running = step { return true } else { return false } }

    private func count(_ icon: String, _ title: String, _ n: Int) -> some View {
        HStack {
            Label(title, systemImage: icon).font(.app(16, .medium))
            Spacer()
            Text("\(n)").font(.app(17, .bold)).monospacedDigit()
        }
        .foregroundStyle(Theme.text)
        .frame(minHeight: 46)
        .accessibilityElement(children: .combine)
    }

    private func check() async {
        guard case .checking = step else { return }
        let url = file.url
        let result = await Task.detached { Result { try Backup.inspect(url) } }.value
        switch result {
        case .success(let info): step = .ask(info)
        case .failure(let e): step = .failed((e as? BackupError)?.message ?? BackupError.notABackup.message)
        }
    }

    private func run() {
        guard let store = model.store else { return }
        step = .running
        let url = file.url
        Task {
            let result = await Task.detached(priority: .userInitiated) { Result { try Backup.restore(url, into: store, images: Files.images) } }.value
            switch result {
            case .success(let r):
                step = .done(r)
                model.refresh()
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                let reminds = await ReminderCenter.shared.askIfNeeded()
                let wakes = model.wakes ? await AlarmCenter.shared.askIfNeeded() : false
                if reminds || wakes { model.refresh() }
            case .failure(let e):
                step = .failed((e as? BackupError)?.message ?? BackupError.damaged.message)
            }
        }
    }
}
