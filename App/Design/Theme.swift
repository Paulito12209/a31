import A31Core
import SwiftUI
import UIKit

/// Farben und Schriften an einer Stelle. Jede Farbe hat einen hellen und einen dunklen Wert.
/// Die Werte sind die des blauen Themas, die anderen Themen rechnet `AppTheme` daraus um.
enum Theme {
    // Flächen
    static var background: Color { color(0xF4FAFD, 0x060A22) }
    static var surface: Color { color(0xFFFFFF, 0x11173C) }
    static var soft: Color { color(0xE3F4FC, 0x1A2154) }
    /// Vertiefte Fläche in einer Karte, immer dunkler als die Karte selbst
    static var well: Color { color(0xD6EDF8, 0x060A22) }
    static var border: Color { color(0xC6E3F0, 0x2B3468) }
    static var tint: Color { color(0xBEE6F7, 0x163C56) }
    static var paper: Color { color(0xFFFFFF, 0x0E1437) }
    static var paperLine: Color { color(0xBFE4F4, 0x24305F) }
    static var paperBorder: Color { color(0xCFE8F3, 0x252D63) }
    // Große Karte
    static var hero: Color { color(0x121B5C, 0x18205A) }
    static var heroTile: Color { color(0x232C6E, 0x242C6C) }
    static let onHero = Color.white
    /// Runder Knopf im oberen Bereich der Startseite: im Dunkeln wie der Hintergrund der Seite
    static var heroStat: Color { color(0xFFFFFF, 0x060A22) }
    // Oberer Bereich der Startseite: hell hellblau, im Dunkeln dunkelblau
    static var day: Color { color(0xBEE6F7, 0x18205A) }
    static var onDay: Color { color(0x121B5C, 0xFFFFFF) }
    /// Kästchen darin, immer gegenläufig zum Grund
    static var dayBox: Color { color(0x121B5C, 0xBEE6F7) }
    static var onDayBox: Color { color(0xFFFFFF, 0x121B5C) }
    /// Symbol neben dem Bären und die Sonne: Gelb ist auf Hellblau kaum zu sehen
    static var dayMotif: Color { color(0x121B5C, 0xFFE9A8) }
    static var sunny: Color { color(0xE08A00, 0xFFE9A8) }
    // Wetter auf der Startseite
    static var sun: Color { color(0xFFC933, 0xFFCF4D) }
    static var moon: Color { color(0xFFFFFF, 0xE6E9F2) }
    static var crater: Color { alpha(0x6B7285, 0.20, 0x6B7285, 0.28) }
    static var cloud: Color { alpha(0xFFFFFF, 0.80, 0xFFFFFF, 0.15) }
    static var rainCloud: Color { alpha(0x5B6478, 0.26, 0xFFFFFF, 0.17) }
    static var mist: Color { alpha(0xFFFFFF, 0.75, 0xFFFFFF, 0.17) }
    static var rain: Color { color(0x2A86C4, 0x8AD6F5) }
    static var confetti: [Color] { [color(0xEF5262, 0xFF7982), color(0xE08A00, 0xFFD47C), color(0x8B6BE0, 0xA98BF2), Color.white] }
    // Angeschnittene Kreise auf den Karten
    static var decoOnHero: Color { alpha(0xFFFFFF, 0.35, 0xFFFFFF, 0.10) }
    static var decoOnDay: Color { alpha(0xFFFFFF, 0.40, 0xFFFFFF, 0.10) }
    static var decoOnTint: Color { alpha(0xFFFFFF, 0.40, 0xFFFFFF, 0.10) }
    static var decoOnSky: Color { alpha(0xFFFFFF, 0.45, 0xFFFFFF, 0.30) }
    // Schwebende Navigation
    static var nav: Color { color(0x121B5C, 0x1A2154) }
    /// Offener Reiter in der Leiste
    static var navActive: Color { color(0xBEE6F7, 0xBEE6F7) }
    static var navy: Color { color(0x121B5C, 0x121B5C) }
    static var sky: Color { color(0x55C3EE, 0x55C3EE) }
    /// Pause in der Dynamic Island, dort ist der Grund immer dunkel
    static var pause: Color { color(0xFFE9A8, 0xFFE9A8) }
    // Schrift
    static var text: Color { color(0x121B5C, 0xEEF6FB) }
    static var muted: Color { color(0x545C8A, 0xAEB6DC) }
    // Bedienung
    static var accent: Color { color(0x121B5C, 0x8AD6F5) }
    /// Helleres Blau für Abschnittstitel unter einem großen Titel und für das volle Zahnrad
    static var highlight: Color { color(0x2A86C4, 0x8AD6F5) }
    static var primary: Color { color(0x121B5C, 0xEEF6FB) }
    static var onPrimary: Color { color(0xFFFFFF, 0x121B5C) }
    static var danger: Color { color(0xB3261E, 0xFFB4AB) }
    static var warn: Color { color(0xFFE9A8, 0x4A3B0A) }
    static var onWarn: Color { color(0x4A3600, 0xFFE9A8) }

    // Abstände und Rundungen
    static let screenPadding: CGFloat = 20
    static let gap: CGFloat = 14
    static let cardRadius: CGFloat = 26
    static let heroRadius: CGFloat = 34
    static let tileRadius: CGFloat = 18

    private static func hex(_ v: UInt32) -> UIColor {
        UIColor(red: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    private static let choice = ThemeChoice()

    /// Gewähltes Thema. Wer in `body` eine Farbe benutzt, wird beim Wechsel von selbst neu gezeichnet.
    static var current: AppTheme {
        get { choice.theme }
        set { if choice.theme != newValue { choice.theme = newValue } }
    }

    private static func color(_ light: UInt32, _ dark: UInt32) -> Color { choice.color(light, dark) }

    /// Kostprobe eines Themas für die Auswahl: helle und kräftige Farbe
    static func sample(_ theme: AppTheme) -> (pastel: Color, ink: Color) {
        (Color(uiColor: hex(theme.color(0xBEE6F7))), Color(uiColor: hex(theme.color(0x121B5C))))
    }

    /// Farbe des Fells für die Auswahl
    static func fur(_ bear: BearColor) -> Color {
        switch bear {
        case .sky: Color(uiColor: hex(0x86CBF2))
        case .white: Color(uiColor: hex(0xF7F7F8))
        case .red: Color(uiColor: hex(0xFBA6A4))
        case .yellow: Color(uiColor: hex(0xF2DC86))
        case .orange: Color(uiColor: hex(0xF3B98C))
        case .mint: Color(uiColor: hex(0x98DDA4))
        case .lilac: Color(uiColor: hex(0xC9B4F2))
        case .beige: Color(uiColor: hex(0xD9C8B4))
        }
    }

    /// Merkt sich fertige Farben, damit gleiche Farben beim Zeichnen auch gleich bleiben.
    @Observable
    fileprivate final class ThemeChoice: @unchecked Sendable {
        var theme = AppTheme.standard
        @ObservationIgnored private var made: [Key: Color] = [:]
        @ObservationIgnored private let lock = NSLock()

        private struct Key: Hashable {
            let theme: AppTheme
            let light, dark: UInt32
        }

        func color(_ light: UInt32, _ dark: UInt32) -> Color {
            let theme = theme
            return lock.withLock {
                let key = Key(theme: theme, light: light, dark: dark)
                if let color = made[key] { return color }
                let day = hex(theme.color(light)), night = hex(theme.color(dark))
                let color = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? night : day })
                made[key] = color
                return color
            }
        }
    }

    private static func alpha(_ light: UInt32, _ a: CGFloat, _ dark: UInt32, _ b: CGFloat) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? hex(dark).withAlphaComponent(b) : hex(light).withAlphaComponent(a) })
    }

    /// Titel in der Navigationsleiste in der Schrift der App.
    @MainActor
    static func applyNavigationFonts() {
        let bar = UINavigationBar.appearance()
        let ink = UIColor(text)
        let large = UIFont(name: "Outfit-Bold", size: 32) ?? .boldSystemFont(ofSize: 32)
        bar.largeTitleTextAttributes = [.font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: large, maximumPointSize: 40), .foregroundColor: ink]
        bar.titleTextAttributes = [.font: titleFont, .foregroundColor: ink]
    }

    /// Kleiner Titel in der Mitte
    static var titleFont: UIFont {
        UIFontMetrics(forTextStyle: .headline).scaledFont(for: UIFont(name: "Outfit-SemiBold", size: 17) ?? .boldSystemFont(ofSize: 17), maximumPointSize: 22)
    }
}

extension Image {
    /// Zeichnung in den Farben des Themas. Die Fassungen erzeugt `scripts/theme-art.sh`.
    static func themed(_ name: String) -> Image {
        Image(Theme.current == .blue ? name : "\(name)-\(Theme.current.rawValue)")
    }
}

extension Font {
    /// Outfit, wächst mit der in iOS eingestellten Schriftgröße.
    static func app(_ size: CGFloat, _ weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        let name: String
        switch weight {
        case .bold, .heavy, .black: name = "Outfit-Bold"
        case .semibold: name = "Outfit-SemiBold"
        case .medium: name = "Outfit-Medium"
        default: name = "Outfit-Regular"
        }
        return .custom(name, size: size, relativeTo: style)
    }

    static func serif(_ size: CGFloat) -> Font { .custom("InstrumentSerif-Italic", size: size, relativeTo: .title) }
}

// MARK: Bausteine

struct PrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(17, .semibold))
            .foregroundStyle(Theme.onPrimary)
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.horizontal, 16)
            .background(Theme.primary, in: Capsule())
            .opacity(enabled ? 1 : 0.4)
            .pressed(configuration.isPressed)
    }
}

struct SoftButton: ButtonStyle {
    var color = Theme.text
    var fill = Theme.soft

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(16, .semibold))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 14)
            .background(fill, in: Capsule())
            .contentShape(Capsule())
            .pressed(configuration.isPressed)
    }
}

/// Karten und Kacheln, die man antippen kann.
struct PressableCard: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.85 : 1)
            .pressed(configuration.isPressed, scale: 0.98)
    }
}

private extension View {
    /// Knöpfe geben beim Drücken leicht nach.
    func pressed(_ on: Bool, scale: CGFloat = 0.97) -> some View {
        scaleEffect(on ? scale : 1).animation(.snappy(duration: 0.18), value: on)
    }
}

extension View {
    func card(_ color: Color = Theme.surface, radius: CGFloat = Theme.cardRadius, padding: CGFloat = 18) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(color, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    /// Knopf, der beim Scrollen unten stehen bleibt. Der Inhalt verschwimmt dahinter wie bei der Tab-Leiste.
    func bottomBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) { bar() }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background { BarBackdrop().padding(.top, -BarBackdrop.above).ignoresSafeArea(edges: .bottom) }
        }
    }

    /// Einheitliches Blatt: Hintergrund, Titel immer in der Mitte und „Abbrechen“ links oben.
    /// Würde der Text den Titel verschieben, steht dort ein X.
    func sheetTitle(_ title: String, cancel: String = "Abbrechen", onCancel: @escaping () -> Void) -> some View {
        modifier(SheetTitle(title: title, cancel: cancel, placement: .cancellationAction, onCancel: onCancel))
    }

    /// Blatt nur zum Lesen: „Fertig“ steht wie in iOS üblich rechts oben.
    func sheetTitle(_ title: String, onDone: @escaping () -> Void) -> some View {
        modifier(SheetTitle(title: title, cancel: "Fertig", placement: .topBarTrailing, onCancel: onDone))
    }
}

private struct SheetTitle: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize // Titel wächst mit, also neu messen
    let title: String
    let cancel: String
    let placement: ToolbarItemPlacement
    let onCancel: () -> Void
    @State private var width: CGFloat = 0

    private var fits: Bool {
        TitleBar.fitsLabel(width: width, title: measure(title, Theme.titleFont), label: measure(cancel, .systemFont(ofSize: 17, weight: .medium)))
    }

    private func measure(_ text: String, _ font: UIFont) -> CGFloat { (text as NSString).size(withAttributes: [.font: font]).width }

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: placement) {
                    Button(action: onCancel) {
                        if fits { Text(cancel) } else { Image(systemName: "xmark") }
                    }
                    .accessibilityLabel(cancel)
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

/// Verlauf hinter allem, was unten steht (Tab-Leiste, Knöpfe): Inhalt verschwimmt nach unten hin, damit er nicht damit konkurriert.
struct BarBackdrop: View {
    /// So weit beginnt der Verlauf über der Leiste
    static let above: CGFloat = 20

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.7), location: 0.7), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom))
            LinearGradient(stops: [
                .init(color: Theme.background.opacity(0), location: 0), .init(color: Theme.background.opacity(0.55), location: 0.35),
                .init(color: Theme.background.opacity(0.85), location: 0.7), .init(color: Theme.background.opacity(0.95), location: 1),
            ], startPoint: .top, endPoint: .bottom)
        }
        .allowsHitTesting(false)
    }
}

/// Überschrift mit kursivem Serifen-Wort, z. B. „Was *jetzt*?“.
struct SerifHeading: View {
    let before: String
    let serif: String
    var after = ""
    /// Kleiner, für die Leiste oben
    var inBar = false

    var body: some View {
        let sans = Font.app(inBar ? 22 : 28, .bold, relativeTo: .title)
        (Text(before).font(sans) + Text(serif).font(.serif(inBar ? 25 : 32)) + Text(after).font(sans))
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityLabel(before + serif + after)
            .accessibilityAddTraits(.isHeader)
    }
}

extension View {
    /// Angeschnittener Kreis in einer Kartenecke, nur Schmuck. Mitte relativ zur Ecke verschoben.
    func deco(_ size: CGFloat, _ color: Color, _ corner: Alignment = .topTrailing, x: CGFloat, y: CGFloat) -> some View {
        background(alignment: corner) {
            Circle().fill(color).frame(width: size, height: size).offset(x: x, y: y).accessibilityHidden(true)
        }
    }
}

struct SectionHeader: View {
    let title: String
    var color = Theme.text
    var body: some View {
        Text(title)
            .font(.app(20, .semibold, relativeTo: .title3))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

struct EmptyHint<Artwork: View>: View {
    let title: String
    let text: String
    @ViewBuilder let artwork: () -> Artwork

    var body: some View {
        VStack(spacing: 10) {
            artwork().font(.system(size: 34, weight: .medium)).foregroundStyle(Theme.sky).accessibilityHidden(true)
            Text(title).font(.app(19, .bold)).foregroundStyle(Theme.text)
            Text(text).font(.app(15)).foregroundStyle(Theme.muted)
        }
        .multilineTextAlignment(.center)
        .padding(28)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

extension EmptyHint where Artwork == Image {
    init(icon: String, title: String, text: String) {
        self.init(title: title, text: text) { Image(systemName: icon) }
    }
}

/// Auswahl-Kapsel für Filter und Vorlagen.
struct Chip: View {
    let title: String
    /// Anzahl hinter dem Titel, in der Akzentfarbe
    var count: Int?
    var detail: String?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button {
            UISelectionFeedbackGenerator().selectionChanged()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(title)
                    if let count { Text("\(count)").monospacedDigit().foregroundStyle(selected ? Theme.onPrimary.opacity(0.65) : Theme.highlight) }
                }
                .font(.app(15, .semibold))
                if let detail { Text(detail).font(.app(13, relativeTo: .footnote)).opacity(0.8) }
            }
            .foregroundStyle(selected ? Theme.onPrimary : Theme.text)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .padding(.vertical, detail == nil ? 0 : 6)
            .background(selected ? Theme.primary : Theme.soft, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(PressableCard())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
