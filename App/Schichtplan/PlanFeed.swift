import A31Core
import SwiftUI

/// Eigene Seite für die aufgehobenen Pläne.
struct PlansView: View {
    @Environment(AppModel.self) private var model
    @Environment(TabBarState.self) private var bar
    @State private var scanning = false
    @State private var before = 0
    @State private var viewing: PlanPhoto?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 4) {
                        if !bar.layout.contains(.plans) {
                            Button { bar.back() } label: { Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold)).frame(width: 36, height: 44, alignment: .leading) }
                                .accessibilityLabel("Zurück")
                        }
                        SerifHeading(before: "Schicht", serif: "pläne")
                        Spacer()
                        Button(action: scan) { Image(systemName: "plus").font(.system(size: 19, weight: .semibold)).frame(width: 44, height: 44).background(Theme.tint, in: Circle()) }
                            .accessibilityLabel("Plan scannen")
                    }
                    .foregroundStyle(Theme.text)
                    PlanFeed(open: { viewing = $0 })
                    if model.photos.isEmpty { Button("Plan scannen", action: scan).buttonStyle(PrimaryButton()) }
                }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .tabScreen(.plans)
            .ownHeader()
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
        .fullScreenCover(item: $viewing) { PlanPhotoViewer(photo: $0) }
    }

    private func scan() {
        before = model.photos.count
        scanning = true
    }
}

/// Aufgehobene Plan-Fotos, neueste Woche zuerst.
struct PlanFeed: View {
    @Environment(AppModel.self) private var model
    let open: (PlanPhoto) -> Void
    @State private var shownWeeks = 4
    @State private var deleting: PlanPhoto?

    private struct Week: Identifiable {
        let id: DayKey
        let photos: [PlanPhoto]
    }

    private var weeks: [Week] {
        Dictionary(grouping: model.photos, by: \.weekStart).map { Week(id: $0.key, photos: $0.value) }.sorted { $0.id > $1.id }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if weeks.isEmpty {
                EmptyHint(icon: "photo.on.rectangle.angled", title: "Noch kein Plan", text: "Gescannte Pläne kannst du hier nachschauen. Namen sind schwarz.").background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            }
            ForEach(weeks.prefix(shownWeeks)) { w in
                Text(Dates.weekLabel(w.id)).font(.app(15, .semibold)).foregroundStyle(Theme.muted).padding(.top, 4)
                ForEach(w.photos) { p in
                    Button { open(p) } label: {
                        LocalImage(file: p.file, edge: 1000)
                            .aspectRatio(min(2.2, max(0.9, CGFloat(p.width) / CGFloat(p.height))), contentMode: .fit)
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
        .alert("Foto löschen?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { p in
            Button("Abbrechen", role: .cancel) {}
            Button("Löschen", role: .destructive) { withAnimation { model.deletePhoto(p) } }
        } message: { _ in
            Text("Deine Schichten bleiben eingetragen.")
        }
    }
}

/// Plan groß ansehen, eigene Zeile hervorgehoben.
struct PlanPhotoViewer: View {
    @Environment(\.dismiss) private var dismiss
    let photo: PlanPhoto
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let image { ZoomView(image: image, highlight: photo.row, fillHeight: true).ignoresSafeArea() } else { ProgressView().tint(.white) }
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
        .task { image = await ImageStore.load(photo.file, edge: 2000) }
    }
}
