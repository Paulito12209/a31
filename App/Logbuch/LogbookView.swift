import A31Core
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
    @State private var filter = Filter.all
    @State private var oldestFirst = false
    @State private var deleting: LogSummary?

    private struct DayGroup: Identifiable {
        let id: DayKey
        var entries: [LogSummary]
    }

    private var visible: [LogSummary] {
        let words = query.split(separator: " ")
        return model.entries.filter { e in
            !e.isEmpty && filter.matches(e) && words.allSatisfy { e.title.localizedStandardContains($0) || e.preview.localizedStandardContains($0) }
        }
    }

    private var groups: [DayGroup] {
        let list = Dictionary(grouping: visible) { Dates.dayKey($0.createdAt) }.map { DayGroup(id: $0.key, entries: oldestFirst ? $0.value.reversed() : $0.value) }
        return list.sorted { oldestFirst ? $0.id < $1.id : $0.id > $1.id }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if model.entries.contains(where: { !$0.isEmpty }) {
                        filters
                        if visible.isEmpty { EmptyHint(icon: "magnifyingglass", title: "Nichts gefunden", text: "Andere Suche oder anderer Filter?") }
                    } else {
                        EmptyHint(icon: "book.closed", title: "Dein Logbuch ist leer", text: "Notizen, Checklisten und Fotos, nur für dich auf diesem iPhone.")
                        Button("Ersten Eintrag schreiben", action: create).buttonStyle(PrimaryButton())
                    }
                    ForEach(groups) { g in
                        Text(Dates.dayHeading(g.id)).font(.app(15, .semibold)).foregroundStyle(Theme.muted).padding(.top, 10).accessibilityAddTraits(.isHeader)
                        ForEach(g.entries) { entry in
                            NavigationLink(value: entry.id) { LogCard(entry: entry) }
                                .buttonStyle(PressableCard())
                                .contextMenu { Button("Löschen", systemImage: "trash", role: .destructive) { deleting = entry } }
                        }
                    }
                }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.bottom, 28)
            }
            .scrollDismissesKeyboard(.immediately)
            .tabScreen(.log, collapses: true)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Logbuch")
            .searchable(text: $query, prompt: "Suchen")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Reihenfolge", selection: $oldestFirst) {
                            Text("Neueste zuerst").tag(false)
                            Text("Älteste zuerst").tag(true)
                        }
                    } label: { Label("Sortieren", systemImage: "arrow.up.arrow.down") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: create) { Label("Neuer Eintrag", systemImage: "plus") }
                }
            }
            .navigationDestination(for: String.self) { NoteView(entryId: $0) }
        }
        .onChange(of: path) { _, new in
            bar.covered = !new.isEmpty
            bar.collapsed = false
        }
        .alert("Eintrag löschen?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { entry in
            Button("Abbrechen", role: .cancel) {}
            Button("Löschen", role: .destructive) { withAnimation { model.deleteEntry(entry.id) } }
        } message: { entry in
            Text(entry.images.isEmpty ? "Der Text wird endgültig gelöscht." : "Text und Bilder werden endgültig gelöscht.")
        }
    }

    private var filters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Filter.allCases) { f in
                    Chip(title: "\(f.rawValue) \(model.entries.filter { !$0.isEmpty && f.matches($0) }.count)", selected: filter == f) { withAnimation(.snappy) { filter = f } }
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private func create() {
        if let id = model.change({ try $0.createLogEntry() }) { path.append(id) }
    }
}

private struct LogCard: View {
    let entry: LogSummary

    var body: some View {
        HStack(spacing: 14) {
            if let first = entry.images.first {
                LocalImage(file: first.file, edge: 400)
                    .frame(width: 96, height: 112)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(alignment: .bottomTrailing) {
                        if entry.images.count > 1 {
                            Label("\(entry.images.count)", systemImage: "photo.on.rectangle").font(.app(12, .semibold, relativeTo: .caption))
                                .foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 4).background(.black.opacity(0.55), in: Capsule()).padding(5)
                        }
                    }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(entry.title.isEmpty ? (entry.preview.isEmpty ? "Ohne Text" : "Notiz") : entry.title).font(.app(18, .bold)).foregroundStyle(Theme.text).lineLimit(2)
                if !entry.preview.isEmpty { Text(entry.preview).font(.app(15)).foregroundStyle(Theme.muted).lineLimit(3) }
                Text("\(Dates.time(entry.createdAt)) Uhr").font(.app(13, relativeTo: .caption)).foregroundStyle(Theme.muted)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .card(padding: 14)
        .accessibilityElement(children: .combine)
        .accessibilityValue(entry.images.isEmpty ? "" : entry.images.count == 1 ? "1 Bild" : "\(entry.images.count) Bilder")
    }
}
