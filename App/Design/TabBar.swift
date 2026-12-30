import A31Core
import SwiftUI

extension AppTab {
    var title: String {
        switch self {
        case .home: return "Startseite"
        case .plans: return "Schichtpläne"
        case .times: return "Zeiterfassung"
        case .log: return "Logbuch"
        case .more: return "Mehr"
        }
    }

    /// Für die Leiste, neben dem Plus ist wenig Platz.
    var shortTitle: String {
        switch self {
        case .home: return "Start"
        case .plans: return "Pläne"
        case .times: return "Zeiten"
        case .log: return "Logs"
        default: return title
        }
    }

    /// Was das Plus neben der Leiste auf dieser Seite anlegt. `nil`: erst fragen
    var addLabel: String? {
        switch self {
        case .home: return "Schicht eintragen"
        case .plans: return "Plan scannen"
        case .times: return "Zeiten nachtragen"
        case .log: return "Neuer Eintrag"
        case .more: return nil
        }
    }

    var addIcon: String {
        switch self {
        case .home: return "calendar.badge.plus"
        case .plans: return "doc.text.viewfinder"
        case .times: return "clock"
        default: return "square.and.pencil"
        }
    }
}

extension TrackingAction {
    var icon: String {
        switch self {
        case .startShift, .endBreak: "play.fill"
        case .startBreak: "pause.fill"
        case .endShift: "stop.fill"
        }
    }

    var buttonLabel: String {
        switch self {
        case .startShift: "Schicht starten"
        case .startBreak: "Pause starten"
        case .endBreak: "Weiter arbeiten"
        case .endShift: "Feierabend"
        }
    }
}

/// Zustand der schwebenden Navigation, geteilt mit allen Hauptseiten.
@MainActor
@Observable
final class TabBarState {
    var tab = AppTab.home
    /// Reiter weggeklappt, weil im Logbuch nach unten gescrollt wird. Der Knopf daneben bleibt, etwas kleiner.
    var collapsed = false
    /// Notiz offen: gar keine Leiste
    var covered = false
    /// Blatt von unten offen, es liegt auf derselben Höhe wie die Leiste
    var panelOpen = false
    /// Seite, auf der das Plus gerade etwas anlegen soll, siehe `onAdd`
    var adding: AppTab?
    /// Einstellungen offen, sie liegen über allem
    private(set) var settingsOpen = false
    /// steigt, wenn der aktive Reiter noch einmal angetippt wird
    private(set) var taps: [AppTab: Int] = [:]
    /// Platz, den die Leiste über dem sicheren Bereich braucht
    var space: CGFloat = 0
    /// Woche, die die Startseite als Nächstes zeigen soll (nach einem Scan auf einer anderen Seite)
    var showWeek: DayKey?
    /// Eintrag, den das Logbuch als Nächstes öffnen soll (nach dem Teilen eines Bildes)
    var showEntry: String?
    /// Seite, von der aus eine nicht angepinnte Seite geöffnet wurde
    private var origin = AppTab.more

    /// Liegt wie das Erscheinungsbild in einer kleinen Datei, gilt nur für dieses iPhone.
    private static let file = Files.documents.appendingPathComponent("tabs.txt")
    var layout: TabLayout = (try? String(contentsOf: file, encoding: .utf8)).map(TabLayout.init(saved:)) ?? .standard {
        didSet { try? layout.saved.write(to: Self.file, atomically: true, encoding: .utf8) }
    }

    /// Leiste samt Knopf weg
    var hidden: Bool { panelOpen || (covered && tab == .log) }
    /// Mitte des kleinen Knopfs über dem sicheren Bereich, solange die Reiter weggeklappt sind
    var compactCenter: CGFloat { space - FloatingTabBar.height + FloatingTabBar.compactButton / 2 }
    /// Reiter, der in der Leiste hervorgehoben ist: nicht angepinnte Seiten gehören zu „Mehr“.
    var active: AppTab { layout.contains(tab) ? tab : .more }

    func openSettings() { withAnimation(.smooth(duration: 0.45)) { settingsOpen = true } }
    func closeSettings() { withAnimation(.smooth(duration: 0.35)) { settingsOpen = false } }

    func select(_ new: AppTab) {
        if settingsOpen { closeSettings() }
        if new == tab {
            taps[new, default: 0] += 1
        } else {
            if layout.contains(tab) { origin = tab }
            tab = new
        }
        collapsed = false
    }

    /// Plus neben der Leiste, bei Bedarf erst zur passenden Seite.
    func add(on page: AppTab) {
        if tab != page { select(page) }
        adding = page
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

/// Schwebende Pille mit den angepinnten Reitern, der aktive ist hell. Rechts daneben das Plus für die offene Seite, bei der Zeiterfassung Start und Pause.
struct FloatingTabBar: View {
    @Environment(AppModel.self) private var model
    @Environment(TabBarState.self) private var bar
    @Environment(ActionPanels.self) private var panels
    static let height: CGFloat = 68
    /// Knopf neben der Leiste, wenn die Reiter weggeklappt sind
    static let compactButton: CGFloat = 60
    /// Abstand zum unteren Bildschirmrand
    static func gap(safeArea: CGFloat) -> CGFloat { max(16, safeArea - 8) }

    var body: some View {
        GeometryReader { g in
            let bottom = Self.gap(safeArea: g.safeAreaInsets.bottom)
            let hidden = bar.hidden
            let compact = bar.collapsed
            ZStack(alignment: .bottom) {
                BarBackdrop().frame(height: bottom + Self.height + BarBackdrop.above).opacity(hidden || compact ? 0 : 1)
                HStack(spacing: 8) {
                    HStack(spacing: 2) {
                        ForEach(bar.layout.bar, id: \.self) { button($0) }
                    }
                    .animation(.snappy, value: bar.layout)
                    .padding(6)
                    .frame(height: Self.height)
                    .background(Theme.nav, in: RoundedRectangle(cornerRadius: 34, style: .continuous))
                    .offset(y: compact ? 140 : 0)
                    .accessibilityHidden(compact)
                    addButton
                        .scaleEffect(compact ? Self.compactButton / Self.height : 1, anchor: .bottomTrailing)
                }
                .shadow(color: Theme.navy.opacity(0.18), radius: 16, y: 8)
                .padding(.horizontal, Theme.screenPadding)
                .padding(.bottom, bottom)
                .offset(y: hidden ? 140 : 0)
                .background {
                    // Fährt die Leiste gerade erst herein, geht ein schneller Tipp sonst durch sie hindurch auf die Seite
                    if !hidden, !compact { Theme.nav.opacity(0.001) }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Hauptnavigation")
                .accessibilityHidden(hidden)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea(.container, edges: .bottom)
            .animation(.easeOut(duration: 0.24), value: hidden)
            .animation(.smooth(duration: 0.3), value: compact)
            .onChange(of: bottom - g.safeAreaInsets.bottom, initial: true) { _, gap in bar.space = Self.height + gap }
        }
        .ignoresSafeArea(.keyboard)
        .onChange(of: bar.tab) { panels.close() } // ein Blatt gehört zur Seite, auf der es aufging
    }

    @ViewBuilder
    private var addButton: some View {
        // Im Logbuch das Notiz-Zeichen von der Kachel auf der Startseite
        let plus = roundIcon(bar.tab == .log ? bar.tab.addIcon : "plus")
        Group {
            if bar.tab == .times {
                trackingMenu
            } else if let label = bar.tab.addLabel {
                Button { bar.add(on: bar.tab) } label: { plus }.accessibilityLabel(label)
            } else {
                Button {
                    panels.show("Hinzufügen", AppTab.allCases.compactMap { page in
                        page.addLabel.map { PanelAction(title: $0, icon: page.addIcon) { bar.add(on: page) } }
                    })
                } label: { plus }
                    .accessibilityLabel("Hinzufügen")
            }
        }
        .buttonStyle(PressableCard())
    }

    private func roundIcon(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 24, weight: .semibold)).foregroundStyle(.white)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: Self.height, height: Self.height)
            .background(Theme.nav, in: Circle())
            .contentShape(Circle())
    }

    /// Antippen: starten, Pause oder weiter, immer mit Rückfrage. Gedrückt halten: alles andere.
    private var trackingMenu: some View {
        let actions = TrackingState.allowed(model.tracking.status)
        let main = actions[0]
        return Button { model.ask(main) } label: { roundIcon(main.icon) }
            .accessibilityLabel(main.buttonLabel)
            .holdPanel("Zeiterfassung") {
                actions.map { a in PanelAction(title: a.buttonLabel, icon: a.icon) { model.ask(a) } }
                    + [PanelAction(title: "Zeiten nachtragen", icon: "clock") { bar.add(on: .times) }]
            }
    }

    /// Angepinnte Reiter zeigen beim Gedrückthalten ein Blatt.
    @ViewBuilder
    private func button(_ tab: AppTab) -> some View {
        let active = bar.active == tab
        Group {
            if tab.isFixed {
                Button { bar.select(tab) } label: { label(tab, active: active) }
            } else {
                Button { bar.select(tab) } label: { label(tab, active: active) }
                    .holdPanel(tab.title) { bar.pinActions(tab) }
            }
        }
        .buttonStyle(PressableCard())
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func label(_ tab: AppTab, active: Bool) -> some View {
        let names = model.showsTabNames
        let size: CGFloat = names ? 20 : 25
        return VStack(spacing: 2) {
            TabIcon(tab: tab).stroke(style: StrokeStyle(lineWidth: names ? 1.7 : 2, lineCap: .round, lineJoin: .round)).frame(width: size, height: size)
            if names { Text(tab.shortTitle).font(.app(13, .semibold)).lineLimit(1).minimumScaleFactor(0.75) }
        }
        .foregroundStyle(active ? Theme.navy : .white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(active ? Theme.navActive : .clear, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .contentShape(Rectangle())
    }
}

extension TabBarState {
    /// Verschieben, anpinnen und entfernen: für die Leiste und die Karten unter „Mehr“.
    func pinActions(_ tab: AppTab) -> [PanelAction] {
        guard layout.contains(tab) else { return [PanelAction(title: "An die Leiste anpinnen", icon: "pin") { self.toggle(tab) }] }
        let moves = [("Nach links", "arrow.left", -1), ("Nach rechts", "arrow.right", 1)].filter { layout.canMove(tab, by: $0.2) }
        return moves.map { title, icon, step in
            PanelAction(title: title, icon: icon) { withAnimation(.snappy) { self.layout.move(tab, by: step) } }
        } + [PanelAction(title: "Aus Tab-Leiste entfernen", icon: "pin.slash") { self.toggle(tab) }]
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
    /// Was das Plus neben der Leiste auf dieser Seite tut.
    func onAdd(_ tab: AppTab, perform action: @escaping () -> Void) -> some View {
        modifier(OnAdd(tab: tab, action: action))
    }

    /// Für die Scroll-Ansicht einer Hauptseite: Platz für die Leiste, erneutes Antippen scrollt nach oben
    /// (`atTop`, wenn sie schon oben ist: Karten und Filter der Seite zurück zum Anfang), auf Wunsch klappt die Leiste beim Runterscrollen weg.
    func tabScreen(_ tab: AppTab, collapses: Bool = false, position: Binding<ScrollPosition>? = nil, atTop: @escaping () -> Void = {}) -> some View {
        modifier(TabScreen(tab: tab, collapses: collapses, given: position, atTop: atTop))
    }
}

private struct OnAdd: ViewModifier {
    @Environment(TabBarState.self) private var bar
    let tab: AppTab
    let action: () -> Void

    func body(content: Content) -> some View {
        content.onChange(of: bar.adding, initial: true) { _, page in
            guard page == tab else { return }
            bar.adding = nil
            action()
        }
    }
}

private struct TabScreen: ViewModifier {
    @Environment(TabBarState.self) private var bar
    let tab: AppTab
    let collapses: Bool
    /// Position der Seite, falls sie selbst scrollen will
    let given: Binding<ScrollPosition>?
    let atTop: () -> Void
    @State private var own = ScrollPosition(edge: .top)
    /// Unterwegs nach oben
    @State private var rising = false
    /// Dabei noch einmal angetippt: nächster Schritt, sobald die Seite oben ist
    @State private var queued = false
    @State private var turn: CGFloat = 0
    @State private var scrolled = false

    private struct Reading: Equatable {
        var y: CGFloat
        var end: CGFloat
    }

    func body(content: Content) -> some View {
        content
            .scrollPosition(given ?? $own)
            .onScrollPhaseChange { _, new in
                guard rising, new == .idle || new == .interacting else { return }
                rising = false
                if queued, new == .idle { atTop() }
                queued = false
            }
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
            .onChange(of: bar.tab) {
                // Mitten im Hochscrollen gewechselt: der nächste Tipp fängt neu an
                rising = false
                queued = false
            }
            .onChange(of: bar.taps[tab]) {
                if rising { return queued = true }
                guard scrolled else { return atTop() }
                rising = true
                withAnimation(.smooth) { (given ?? $own).wrappedValue.scrollTo(edge: .top) }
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
