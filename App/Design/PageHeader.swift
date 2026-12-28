import SwiftUI

/// Kopfzeile einer Hauptseite, steht immer fest, auch beim Herunterziehen: erst groß links, dann klein in der Mitte.
/// Der Knopf rechts bleibt dabei immer erreichbar. Gehört als Erstes in den Inhalt der Scroll-Ansicht.
struct PageHeader: View {
    /// Abstand zum oberen Rand, zugleich der Innenabstand der Seite
    nonisolated static let top: CGFloat = 8
    /// Was unter der Kopfzeile stehen bleiben soll, rastet hier ein
    nonisolated static let bottom: CGFloat = top + 44 + 6

    struct Extra {
        let icon: String
        let label: String
        let action: () -> Void
    }

    let before: String
    let serif: String
    let actionLabel: String
    /// klein in der Mitte statt groß links
    let compact: Bool
    /// Trennlinie direkt unter der Kopfzeile; aus, wenn darunter noch etwas stehen bleibt
    var line = false
    /// `nil`: Seite liegt in der Leiste, kein Zurück nötig
    var back: (() -> Void)?
    /// Zweiter Knopf links neben dem Plus
    var extra: Extra?
    let action: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            if let back {
                Button(action: back) { Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold)).frame(width: 36, height: 44, alignment: .leading) }
                    .accessibilityLabel("Zurück")
            }
            SerifHeading(before: before, serif: serif).opacity(compact ? 0 : 1)
            Spacer()
            if let extra {
                Button(action: extra.action) {
                    Image(systemName: extra.icon).font(.system(size: 17, weight: .semibold)).contentTransition(.symbolEffect(.replace))
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(extra.label)
            }
            Button(action: action) { Image(systemName: "plus").font(.system(size: 19, weight: .semibold)).frame(width: 44, height: 44).foregroundStyle(Theme.navy).background(Theme.add, in: Circle()) }
                .accessibilityLabel(actionLabel)
        }
        .frame(minHeight: 44)
        .overlay {
            Text(before + serif).font(.app(17, .semibold)).lineLimit(1).dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .opacity(compact ? 1 : 0).allowsHitTesting(false).accessibilityHidden(true)
        }
        .foregroundStyle(Theme.text)
        .background { HeaderBackdrop(above: 160, below: Self.bottom - Self.top - 44, line: line) }
        .animation(.easeOut(duration: 0.18), value: compact)
        .pinned(at: Self.top)
        .zIndex(2)
    }
}

/// Deckende Fläche hinter stehenden Elementen: alles darunter ist klar abgeschnitten, ohne Verlauf.
/// Die feine Linie zeigt, dass Inhalt darunter weiterläuft.
struct HeaderBackdrop: View {
    /// Überstand nach oben und unten
    let above: CGFloat
    let below: CGFloat
    let line: Bool

    var body: some View {
        Theme.background
            .overlay(alignment: .bottom) { Theme.border.frame(height: 1).opacity(line ? 1 : 0).animation(.easeOut(duration: 0.18), value: line) }
            .padding(.horizontal, -Theme.screenPadding).padding(.top, -above).padding(.bottom, -below)
            .allowsHitTesting(false)
    }
}

extension View {
    /// Steht in der Scroll-Ansicht immer bei `top`, egal wohin gescrollt oder gezogen wird.
    func pinned(at top: CGFloat) -> some View {
        visualEffect { content, g in content.offset(y: top - g.frame(in: .scrollView).minY) }
    }

    /// Bleibt in der Scroll-Ansicht bei `top` stehen, statt nach oben zu verschwinden.
    func sticky(at top: CGFloat) -> some View {
        visualEffect { content, g in content.offset(y: max(0, top - g.frame(in: .scrollView).minY)) }
    }
}
