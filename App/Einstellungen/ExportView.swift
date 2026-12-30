import A31Core
import SwiftUI

/// Zum Lesen und Weiterverwenden: Zeiten als PDF, alles als Tabelle oder JSON.
struct ExportView: View {
    @Environment(AppModel.self) private var model
    @State private var share: SharedFile?
    @State private var busy = false
    @State private var pdf: PDFMaker?

    private enum Kind { case pdf, csv, json }

    var body: some View {
        Form {
            Group {
                Section {
                    button("Zeiten als PDF", "Übersicht nach Monaten, zum Ausdrucken", "doc.richtext", .pdf)
                }
                Section {
                    button("Alles als Tabelle (CSV)", "Für Excel und Numbers", "tablecells", .csv)
                    button("Alles als JSON", "Für andere Programme", "curlybraces", .json)
                } footer: { Text("Ohne Bilder. Zum Umziehen auf ein neues iPhone nimm „Auf neues iPhone umziehen“.") }
            }
            .themedRows()
        }
        .scrollIndicators(.never)
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .disabled(busy)
        .overlay { if busy { ProgressView().controlSize(.large) } }
        .navigationTitle("Als Datei")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $share) { ShareSheet(url: $0.url).presentationDetents([.medium, .large]) }
    }

    private func button(_ title: String, _ text: String, _ icon: String, _ kind: Kind) -> some View {
        Button { Task { await create(kind) } } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title3).frame(width: 30).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.app(16, .semibold))
                    Text(text).font(.app(14, relativeTo: .footnote)).foregroundStyle(Theme.muted)
                }
            }
            .foregroundStyle(Theme.text)
            .frame(minHeight: 48)
        }
    }

    private func create(_ kind: Kind) async {
        guard let store = model.store else { return }
        busy = true
        defer { busy = false }
        let now = Date()
        do {
            let url: URL
            switch kind {
            case .pdf:
                url = Files.temporary("meine-zeiten-\(model.today).pdf")
                let maker = PDFMaker()
                pdf = maker // bis zum Ende festhalten
                defer { pdf = nil }
                guard await maker.make(html: TimesReport(events: model.events, now: now).html(appName: "A31", exportedAt: now), to: url) else { throw CocoaError(.fileWriteUnknown) }
            case .csv:
                url = Files.temporary("a31-export-\(model.today).csv")
                // Kennzeichen am Anfang, damit Excel Umlaute richtig liest
                try ("\u{FEFF}" + store.exportData(appName: "A31", now: now).csv()).write(to: url, atomically: true, encoding: .utf8)
            case .json:
                url = Files.temporary("a31-export-\(model.today).json")
                try store.exportData(appName: "A31", now: now).json().write(to: url, atomically: true, encoding: .utf8)
            }
            share = SharedFile(url: url)
        } catch {
            model.problem = "Die Datei konnte nicht erstellt werden."
        }
    }
}
