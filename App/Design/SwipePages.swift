import SwiftUI

/// Reiter oben auf einer Seite: gewählter Reiter und der Weg dorthin, ob gewischt oder angetippt.
/// Eigenes Objekt, damit beim Wischen nur `SwipePages` neu zeichnet.
@MainActor
@Observable
final class PageSwipe<Page: Hashable> {
    let pages: [Page]
    /// Gewählter Reiter, gilt sofort beim Antippen oder Loslassen
    private(set) var selection: Page
    /// Seite in der Mitte und die, die gerade danebensteht
    fileprivate private(set) var shown: Page
    fileprivate private(set) var next: Page?
    /// `next` steht rechts (1) oder links (-1)
    fileprivate private(set) var side: CGFloat = 1
    fileprivate private(set) var offset: CGFloat = 0
    /// So weit ist die Seite unter die stehende Kopfzeile gescrollt. Die Nachbarseite beginnt trotzdem oben.
    fileprivate private(set) var lift: CGFloat = 0
    /// Breite des Bildschirms und Oberkante der Seite, ändern sich beim Scrollen ständig
    @ObservationIgnored fileprivate var width: CGFloat = 0
    @ObservationIgnored fileprivate var hiddenTop: CGFloat = 0
    /// Nach einem Wechsel aus der Mitte einer Liste: Scroll-Ansicht an den Anfang der neuen Seite setzen
    @ObservationIgnored var onLifted: () -> Void = {}
    /// zählt jede Bewegung, damit das Ende einer alten nichts mehr ändert
    @ObservationIgnored private var move = 0

    init(_ pages: [Page]) {
        self.pages = pages
        selection = pages[0]
        shown = pages[0]
    }

    func select(_ page: Page) {
        guard page != selection else { return }
        finish()
        selection = page
        guard width > 0, !UIAccessibility.isReduceMotionEnabled else { return finish() }
        place(page)
        settleSoon()
    }

    // MARK: Finger

    fileprivate func dragged(_ x: CGFloat) {
        if selection != shown { finish() }
        move += 1 // eine laufende Bewegung endet hier
        let side: CGFloat = x < 0 ? 1 : -1
        let neighbor = neighbor(side)
        if next != neighbor || (neighbor != nil && self.side != side) {
            if let neighbor { place(neighbor) } else { next = nil }
        }
        offset = neighbor == nil ? x * 0.25 : x // am Ende zäh
    }

    fileprivate func released(_ x: CGFloat, velocity: CGFloat) {
        let forward = x * velocity >= 0 || abs(velocity) < 100
        if let next, forward, abs(x + velocity * 0.2) > width * 0.4 {
            UISelectionFeedbackGenerator().selectionChanged()
            selection = next
        }
        settleSoon(velocity)
    }

    private func neighbor(_ side: CGFloat) -> Page? {
        guard let i = pages.firstIndex(of: shown) else { return nil }
        let n = i + Int(side)
        return pages.indices.contains(n) ? pages[n] : nil
    }

    private func place(_ page: Page) {
        side = (pages.firstIndex(of: page) ?? 0) > (pages.firstIndex(of: shown) ?? 0) ? 1 : -1
        lift = hiddenTop
        next = page
    }

    /// Erst im nächsten Durchlauf: Die neue Seite steht dann schon daneben, und die Geste ist zu Ende.
    /// In ihr gestartet, spielt die Bewegung nicht ab.
    private func settleSoon(_ velocity: CGFloat = 0) {
        let current = move
        Task { if move == current { settle(velocity) } }
    }

    private func settle(_ velocity: CGFloat) {
        move += 1
        let current = move
        let target = selection == shown ? 0 : -side * width
        let way = target - offset
        // Schwung des Fingers mitnehmen, gemessen am restlichen Weg
        let speed = abs(way) > 1 ? min(12, max(0, velocity / way)) : 0
        withAnimation(.interpolatingSpring(duration: 0.38, bounce: 0, initialVelocity: speed)) {
            offset = target
        } completion: {
            if self.move == current { self.finish() }
        }
    }

    /// Gewählte Seite steht in der Mitte, die andere verschwindet.
    private func finish() {
        move += 1
        let lifted = selection != shown && lift > 0
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            shown = selection
            next = nil
            offset = 0
            lift = 0
            if lifted { onLifted() }
        }
    }
}

/// Inhalt unter den Reitern, in einer senkrechten Scroll-Ansicht. Die Geste dazu kommt mit `swipesPages` an die Scroll-Ansicht,
/// damit auch die leere Fläche darunter zählt.
struct SwipePages<Page: Hashable, Content: View>: View {
    let swipe: PageSwipe<Page>
    /// Hier beginnt die Seite, wenn Kopfzeile und Reiter oben stehen
    let top: CGFloat
    @ViewBuilder let content: (Page) -> Content

    var body: some View {
        ZStack(alignment: .top) {
            ForEach(swipe.pages.filter { $0 == swipe.shown || $0 == swipe.next }, id: \.self) { page in
                let center = page == swipe.shown
                content(page)
                    .frame(maxWidth: .infinity, alignment: .top)
                    .padding(.top, center ? 0 : swipe.lift)
                    .offset(x: swipe.offset + (center ? 0 : swipe.side * swipe.width))
                    .transition(.identity)
                    .accessibilityHidden(!center)
            }
        }
        .onGeometryChange(for: CGFloat.self) { [top] in max(0, top - $0.frame(in: .scrollView).minY) } action: { swipe.hiddenTop = $0 }
    }
}

extension View {
    /// Für die Scroll-Ansicht um `SwipePages`: seitlich wischen wechselt den Reiter.
    func swipesPages<Page: Hashable>(_ swipe: PageSwipe<Page>) -> some View {
        onGeometryChange(for: CGFloat.self) { $0.size.width } action: { swipe.width = $0 }
            .gesture(SidewaysPan(changed: swipe.dragged, ended: swipe.released))
    }
}

/// Wischen nur zur Seite. Senkrechtes Scrollen, der linke Rand und waagerechte Leisten behalten ihre eigene Geste.
private struct SidewaysPan: UIGestureRecognizerRepresentable {
    let changed: (CGFloat) -> Void
    let ended: (CGFloat, CGFloat) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let pan = gesture as? UIPanGestureRecognizer, let view = pan.view else { return false }
            let speed = pan.velocity(in: view)
            guard abs(speed.x) > abs(speed.y) * 1.5 else { return false }
            let point = pan.location(in: view)
            guard point.x - pan.translation(in: view).x > 24 else { return false } // Rand: zurück
            var hit = view.hitTest(point, with: nil)
            while let v = hit {
                if let scroll = v as? UIScrollView, scroll.contentSize.width > scroll.bounds.width + 1 { return false }
                hit = v.superview
            }
            return true
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let x = pan.translation(in: pan.view).x
        switch pan.state {
        case .began, .changed: changed(x)
        case .ended: ended(x, pan.velocity(in: pan.view).x)
        case .cancelled, .failed: ended(0, 0)
        default: break
        }
    }
}
