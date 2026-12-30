import A31Core
import SwiftUI

/// Wie weit schon gezogen wurde, von 0 bis 1. Eigenes Objekt, damit beim Ziehen nur neu zeichnet, wer es anzeigt.
@MainActor
@Observable
final class PullProgress {
    var value: Double = 0
}

extension View {
    /// Für eine senkrechte Scroll-Ansicht: über den Rand hinaus ziehen löst etwas aus, sobald der Finger `distance` geschafft hat.
    /// Zählt nur, wenn der Finger am Rand ansetzt. Durchscrollen bis zum Rand löst also nie etwas aus.
    func pullAction(_ edge: VerticalEdge, distance: Double, progress: PullProgress, action: @escaping () -> Void) -> some View {
        modifier(PullAction(edge: edge, distance: distance, progress: progress, action: action))
    }
}

extension View {
    /// Für jede Hauptseite: ganz oben nach unten ziehen öffnet die Einstellungen, mit spürbarem Klick.
    /// Der Hinweis erscheint über der Überschrift. Der Inhalt braucht dazu `pullDamped`.
    func pullsSettings(_ progress: PullProgress) -> some View {
        modifier(PullsSettings(progress: progress))
    }

    /// Für den ganzen Inhalt der Scroll-Ansicht: folgt dem Finger beim Ziehen nach unten zäher als sonst.
    func pullDamped() -> some View {
        visualEffect { content, g in content.offset(y: -0.35 * max(0, g.frame(in: .scrollView).minY)) }
    }
}

private struct PullsSettings: ViewModifier {
    @Environment(TabBarState.self) private var bar
    let progress: PullProgress

    func body(content: Content) -> some View {
        content
            .scrollBounceBehavior(.always)
            .pullAction(.top, distance: 200, progress: progress, action: bar.openSettings)
            .overlay(alignment: .top) { PullHint(progress: progress).padding(.top, 6) }
    }
}

/// Erscheint oben, während man nach unten zieht.
private struct PullHint: View {
    let progress: PullProgress

    var body: some View {
        Text("Weiter ziehen für Einstellungen")
            .font(.app(14, .semibold, relativeTo: .footnote)).foregroundStyle(Theme.text)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .opacity(min(1, max(0, (progress.value - 0.3) * 4)))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct PullAction: ViewModifier {
    let edge: VerticalEdge
    let distance: Double
    let progress: PullProgress
    let action: () -> Void
    /// Finger hat am Rand angesetzt und noch nichts ausgelöst
    @State private var armed = false
    @State private var fired = 0

    private struct Reading: Equatable {
        var over: CGFloat
        var height: CGFloat
    }

    func body(content: Content) -> some View {
        content
            .onScrollPhaseChange { old, new, context in
                if new.isFinger {
                    if !old.isFinger { armed = over(context.geometry) > -2 }
                } else {
                    armed = false
                    if progress.value > 0 { withAnimation(.snappy) { progress.value = 0 } }
                }
            }
            .onScrollGeometryChange(for: Reading.self) { g in
                Reading(over: max(0, over(g)), height: g.bounds.height)
            } action: { _, new in
                guard armed else { return }
                let value = PullDistance.progress(overscroll: new.over, height: new.height, needed: distance)
                if progress.value != value { progress.value = value }
                guard value >= 1 else { return }
                armed = false
                fired += 1
                action()
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: fired)
    }

    /// Wie weit der Inhalt über den Rand hinaus steht, negativ davor
    private nonisolated func over(_ g: ScrollGeometry) -> CGFloat {
        let top = -g.contentInsets.top
        switch edge {
        case .top: return top - g.contentOffset.y
        case .bottom: return g.contentOffset.y - max(top, g.contentSize.height + g.contentInsets.bottom - g.containerSize.height)
        }
    }
}

private extension ScrollPhase {
    var isFinger: Bool { self == .tracking || self == .interacting }
}
