import A31Core
import SwiftUI

extension AppTab {
    var title: String {
        switch self {
        case .home: return "Startseite"
        case .plans: return "Schichtpläne"
        case .times: return "Zeiten"
        case .log: return "Logbuch"
        case .more: return "Mehr"
        }
    }

    /// Für die Leiste, wenn mehr als drei Reiter Platz brauchen.
    var shortTitle: String {
        switch self {
        case .home: return "Start"
        case .plans: return "Pläne"
        default: return title
        }
    }
}

/// Zustand der schwebenden Navigation, geteilt mit allen Hauptseiten.
@MainActor
@Observable
final class TabBarState {
    var tab = AppTab.home
    /// weggeklappt, weil im Logbuch nach unten gescrollt wird
    var collapsed = false
    /// Notiz offen: gar keine Leiste
    var covered = false
    /// steigt, wenn der aktive Reiter noch einmal angetippt wird
    private(set) var taps: [AppTab: Int] = [:]
    /// Platz, den die Leiste über dem sicheren Bereich braucht
    var space: CGFloat = 0
    /// Woche, die die Startseite als Nächstes zeigen soll (nach einem Scan auf einer anderen Seite)
    var showWeek: DayKey?
    /// Seite, von der aus eine nicht angepinnte Seite geöffnet wurde
    private var origin = AppTab.more

    /// Liegt wie das Erscheinungsbild in einer kleinen Datei, gilt nur für dieses iPhone.
    private static let file = Files.documents.appendingPathComponent("tabs.txt")
    var layout: TabLayout = (try? String(contentsOf: file, encoding: .utf8)).map(TabLayout.init(saved:)) ?? .standard {
        didSet { try? layout.saved.write(to: Self.file, atomically: true, encoding: .utf8) }
    }

    var hidden: Bool { collapsed || (covered && tab == .log) }
    /// Reiter, der in der Leiste weiß ist: nicht angepinnte Seiten gehören zu „Mehr“.
    var active: AppTab { layout.contains(tab) ? tab : .more }

    func select(_ new: AppTab) {
        if new == tab {
            taps[new, default: 0] += 1
        } else {
            if layout.contains(tab) { origin = tab }
            tab = new
        }
        collapsed = false
    }

    func pin(_ page: AppTab) {
        layout.pin(page)
        // Alles in der Leiste: „Mehr“ gibt es nicht mehr, also gleich zur neuen Seite
        if !layout.contains(tab) { select(page) }
    }

    /// Eine offene Seite bleibt offen und führt dann zurück zu „Mehr“.
    func unpin(_ page: AppTab) {
        layout.unpin(page)
        if tab == page { origin = .more }
    }

    func toggle(_ page: AppTab) {
        UISelectionFeedbackGenerator().selectionChanged()
        withAnimation(.snappy) { if layout.contains(page) { unpin(page) } else { pin(page) } }
    }

    /// Zurück aus einer nicht angepinnten Seite.
    func back() { select(layout.contains(origin) ? origin : .more) }
}

/// Schwebende Pille mit den angepinnten Reitern, der aktive ist weiß.
struct FloatingTabBar: View {
    @Environment(TabBarState.self) private var bar
    static let height: CGFloat = 68

    var body: some View {
        GeometryReader { g in
            let bottom = max(16, g.safeAreaInsets.bottom - 8)
            ZStack(alignment: .bottom) {
                backdrop.frame(height: bottom + Self.height + 20).opacity(bar.hidden ? 0 : 1).allowsHitTesting(false)
                HStack(spacing: 4) {
                    ForEach(bar.layout.bar, id: \.self) { button($0) }
                }
                .animation(.snappy, value: bar.layout)
                .padding(6)
                .frame(height: Self.height)
                .background(Theme.nav, in: RoundedRectangle(cornerRadius: 34, style: .continuous))
                .shadow(color: Theme.navy.opacity(0.18), radius: 16, y: 8)
                .padding(.horizontal, Theme.screenPadding)
                .padding(.bottom, bottom)
                .offset(y: bar.hidden ? 140 : 0)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Hauptnavigation")
                .accessibilityHidden(bar.hidden)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea(.container, edges: .bottom)
            .animation(.easeOut(duration: 0.24), value: bar.hidden)
            .onChange(of: bottom - g.safeAreaInsets.bottom, initial: true) { _, gap in bar.space = Self.height + gap }
        }
        .ignoresSafeArea(.keyboard)
    }

    /// Angepinnte Reiter zeigen beim Gedrückthalten ein Menü.
    @ViewBuilder
    private func button(_ tab: AppTab) -> some View {
        let active = bar.active == tab
        Group {
            if tab.isFixed {
                Button { bar.select(tab) } label: { label(tab, active: active) }
            } else {
                Menu { PinMenu(tab: tab, bar: bar) } label: { label(tab, active: active) } primaryAction: { bar.select(tab) }
                    .menuStyle(.button)
            }
        }
        .buttonStyle(PressableCard())
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func label(_ tab: AppTab, active: Bool) -> some View {
        VStack(spacing: 2) {
            TabIcon(tab: tab).stroke(style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round)).frame(width: 20, height: 20)
            Text(bar.layout.bar.count > 3 ? tab.shortTitle : tab.title).font(.app(13, .semibold)).lineLimit(1).minimumScaleFactor(0.75)
        }
        .foregroundStyle(active ? Theme.navy : .white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(active ? .white : .clear, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .contentShape(Rectangle())
    }

    /// Inhalt verschwimmt nach unten hin, damit er nicht mit der Leiste konkurriert.
    private var backdrop: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.7), location: 0.7), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom))
            LinearGradient(stops: [
                .init(color: Theme.background.opacity(0), location: 0), .init(color: Theme.background.opacity(0.55), location: 0.35),
                .init(color: Theme.background.opacity(0.85), location: 0.7), .init(color: Theme.background.opacity(0.95), location: 1),
            ], startPoint: .top, endPoint: .bottom)
        }
    }
}

/// Verschieben, anpinnen und entfernen: für die Leiste und die Karten unter „Mehr“.
struct PinMenu: View {
    let tab: AppTab
    let bar: TabBarState

    var body: some View {
        if bar.layout.contains(tab) {
            move("Nach links", "arrow.left", -1)
            move("Nach rechts", "arrow.right", 1)
            Button("Aus Tab-Leiste entfernen", systemImage: "pin.slash") { bar.toggle(tab) }
        } else {
            Button("An die Leiste anpinnen", systemImage: "pin") { bar.toggle(tab) }
        }
    }

    @ViewBuilder
    private func move(_ title: String, _ icon: String, _ step: Int) -> some View {
        if bar.layout.canMove(tab, by: step) { Button(title, systemImage: icon) { withAnimation(.snappy) { bar.layout.move(tab, by: step) } } }
    }
}

/// Strich-Symbole aus dem ursprünglichen Entwurf, gezeichnet auf 24 × 24.
struct TabIcon: Shape {
    let tab: AppTab

    func path(in rect: CGRect) -> Path {
        var p = Path()
        func line(_ points: [(CGFloat, CGFloat)], close: Bool = false) {
            p.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            if close { p.closeSubpath() }
        }
        switch tab {
        case .home:
            line([(3, 10.5), (12, 3), (21, 10.5), (21, 21), (15, 21), (15, 15), (9, 15), (9, 21), (3, 21)], close: true)
        case .plans:
            p.addRoundedRect(in: CGRect(x: 3.5, y: 5, width: 17, height: 15.5), cornerSize: CGSize(width: 3, height: 3))
            line([(3.5, 10), (20.5, 10)])
            line([(8, 3), (8, 7)])
            line([(16, 3), (16, 7)])
        case .more:
            for (x, y) in [(4.0, 4.0), (14, 4), (4, 14), (14, 14)] { p.addEllipse(in: CGRect(x: x, y: y, width: 6, height: 6)) }
        case .times:
            p.addEllipse(in: CGRect(x: 4, y: 5, width: 16, height: 16))
            line([(12, 9), (12, 13), (15, 15)])
            line([(9, 2), (15, 2)])
        case .log:
            line([(5, 4), (15, 4), (19, 8), (19, 20), (5, 20)], close: true)
            line([(15, 4), (15, 8), (19, 8)])
            line([(8, 12), (16, 12)])
            line([(8, 16), (13, 16)])
        }
        return p.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24))
    }
}

extension View {
    /// Für die Scroll-Ansicht einer Hauptseite: Platz für die Leiste, erneutes Antippen scrollt nach oben
    /// (`atTop`, wenn sie schon oben ist), auf Wunsch klappt die Leiste beim Runterscrollen weg.
    func tabScreen(_ tab: AppTab, collapses: Bool = false, atTop: @escaping () -> Void = {}) -> some View {
        modifier(TabScreen(tab: tab, collapses: collapses, atTop: atTop))
    }
}

private struct TabScreen: ViewModifier {
    @Environment(TabBarState.self) private var bar
    let tab: AppTab
    let collapses: Bool
    let atTop: () -> Void
    @State private var position = ScrollPosition(edge: .top)
    @State private var turn: CGFloat = 0
    @State private var scrolled = false

    private struct Reading: Equatable {
        var y: CGFloat
        var end: CGFloat
    }

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .onScrollGeometryChange(for: Reading.self) { g in
                Reading(y: g.contentOffset.y + g.contentInsets.top, end: g.contentSize.height - g.containerSize.height) // containerSize ist ohne Ränder
            } action: { _, new in
                if scrolled != (new.y > 20) { scrolled = new.y > 20 }
                if collapses { collapse(new) }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: bar.space).allowsHitTesting(false) }
            // Vom linken Rand wischen, wie überall in iOS. Eigener Streifen, damit darunter nichts mit angetippt wird.
            .overlay(alignment: .leading) {
                if !bar.layout.contains(tab) {
                    Color.clear.frame(width: 18).contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 15).onEnded { g in
                            if g.translation.width > 70, abs(g.translation.height) < 80 { bar.back() }
                        })
                        .accessibilityHidden(true)
                }
            }
            .onChange(of: bar.taps[tab]) {
                if scrolled { withAnimation(.smooth) { position.scrollTo(edge: .top) } } else { atTop() }
            }
    }

    /// Runter: Leiste weg. Schon ein Stück hoch oder ganz oben: wieder da.
    private func collapse(_ r: Reading) {
        guard bar.tab == tab else { return }
        if r.y <= 0 {
            turn = 0
            bar.collapsed = false
            return
        }
        // Gummiband am unteren Ende holt die Leiste nicht zurück
        guard r.y < r.end else {
            turn = r.y
            return
        }
        let delta = r.y - turn
        guard abs(delta) >= 6 else { return }
        turn = r.y
        let next = delta > 0 && r.y > 40
        if bar.collapsed != next { bar.collapsed = next }
    }
}

/// Hauptseiten mit eigener Überschrift statt Navigationsleiste: Inhalt läuft nicht durch Uhrzeit und Akku.
extension View {
    func ownHeader() -> some View {
        toolbarVisibility(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                Color.clear.frame(height: 0).background(Theme.background.opacity(0.92), ignoresSafeAreaEdges: .top)
            }
    }
}
