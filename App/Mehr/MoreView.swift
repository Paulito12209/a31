import A31Core
import SwiftUI

/// Alle Seiten als Karten. Mit der Stecknadel kommen sie in die Leiste oder wieder heraus.
struct MoreView: View {
    @Environment(AppModel.self) private var model
    @Environment(TabBarState.self) private var bar
    @State private var settings = false

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible())]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        SerifHeading(before: "Noch ", serif: "mehr")
                        Spacer()
                        Button { settings = true } label: { Image(systemName: "gearshape").font(.system(size: 22, weight: .medium)).frame(width: 44, height: 44) }
                            .accessibilityLabel("Einstellungen")
                    }
                    .foregroundStyle(Theme.text)
                    if !bar.layout.unpinned.isEmpty { grid(bar.layout.unpinned) }
                    if !bar.layout.pinned.isEmpty {
                        Text("In deiner Leiste").font(.app(15, .semibold)).foregroundStyle(Theme.muted).padding(.top, 8).accessibilityAddTraits(.isHeader)
                        grid(bar.layout.pinned)
                    }
                    Label("Stecknadel antippen: in die Leiste legen oder herausnehmen.", systemImage: "pin")
                        .font(.app(14, relativeTo: .footnote)).foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .tabScreen(.more)
            .ownHeader()
            .background(Theme.background.ignoresSafeArea())
        }
        .sheet(isPresented: $settings) { SettingsView() }
    }

    private func grid(_ tabs: [AppTab]) -> some View {
        LazyVGrid(columns: columns, spacing: 12) { ForEach(tabs, id: \.self) { card($0) } }
    }

    private func card(_ tab: AppTab) -> some View {
        let pinned = bar.layout.contains(tab)
        return Button { bar.select(tab) } label: {
            VStack(alignment: .leading, spacing: 2) {
                TabIcon(tab: tab).stroke(style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(tab == .log ? Theme.navy : Theme.text)
                    .frame(width: 24, height: 24)
                    .frame(width: 48, height: 48)
                    .background(tab == .log ? Theme.sky : tab == .times ? Theme.tint : Theme.soft, in: Circle())
                Spacer(minLength: 18)
                Text(tab.title).font(.app(19, .bold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                Text(detail(tab)).font(.app(14, relativeTo: .footnote)).foregroundStyle(Theme.muted).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(minHeight: 116)
            .card(padding: 16)
            .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        }
        .buttonStyle(PressableCard())
        .contextMenu { menu(tab, pinned: pinned) }
        .overlay(alignment: .topTrailing) {
            Button { toggle(tab) } label: {
                Image(systemName: pinned ? "pin.fill" : "pin").font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(pinned ? Theme.text : Theme.muted)
                    .frame(width: 48, height: 48).contentShape(Rectangle())
            }
            .padding(8)
            .accessibilityLabel(pinned ? "\(tab.title) aus der Leiste nehmen" : "\(tab.title) in die Leiste legen")
        }
    }

    @ViewBuilder
    private func menu(_ tab: AppTab, pinned: Bool) -> some View {
        if pinned {
            if bar.layout.canMove(tab, by: -1) { Button("Nach links", systemImage: "arrow.left") { withAnimation(.snappy) { bar.layout.move(tab, by: -1) } } }
            if bar.layout.canMove(tab, by: 1) { Button("Nach rechts", systemImage: "arrow.right") { withAnimation(.snappy) { bar.layout.move(tab, by: 1) } } }
            Button("Aus der Leiste nehmen", systemImage: "pin.slash") { toggle(tab) }
        } else {
            Button("An die Leiste anpinnen", systemImage: "pin") { toggle(tab) }
        }
    }

    private func toggle(_ tab: AppTab) {
        UISelectionFeedbackGenerator().selectionChanged()
        withAnimation(.snappy) {
            if bar.layout.contains(tab) { bar.layout.unpin(tab) } else { bar.layout.pin(tab) }
        }
    }

    private func detail(_ tab: AppTab) -> String {
        switch tab {
        case .plans: return model.photos.isEmpty ? "Noch kein Plan" : model.photos.count == 1 ? "1 Plan" : "\(model.photos.count) Pläne"
        case .times: return model.tracking.status == .free ? "Arbeit und Pausen" : model.tracking.status == .onBreak ? "Pause läuft" : "Arbeit läuft"
        case .log:
            let n = model.entries.filter { !$0.isEmpty }.count
            return n == 0 ? "Notizen und Fotos" : n == 1 ? "1 Notiz" : "\(n) Notizen"
        default: return ""
        }
    }
}
