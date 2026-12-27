import SwiftUI
import UIKit

/// Farben und Schriften an einer Stelle. Jede Farbe hat einen hellen und einen dunklen Wert.
enum Theme {
    // Flächen
    static let background = color(0xF4FAFD, 0x060A22)
    static let surface = color(0xFFFFFF, 0x11173C)
    static let soft = color(0xE3F4FC, 0x1A2154)
    static let border = color(0xC6E3F0, 0x2B3468)
    static let tint = color(0xBEE6F7, 0x163C56)
    static let paper = color(0xFFFFFF, 0x0E1437)
    static let paperLine = color(0xBFE4F4, 0x24305F)
    static let paperBorder = color(0xCFE8F3, 0x252D63)
    // Große Karte
    static let hero = color(0x121B5C, 0x18205A)
    static let heroTile = color(0x232C6E, 0x242C6C)
    static let onHero = Color.white
    /// Kacheln in der großen Karte: im Dunkeln wie der Hintergrund der Seite
    static let heroStat = color(0xFFFFFF, 0x060A22)
    // Angeschnittene Kreise auf den Karten
    static let decoOnHero = alpha(0xFFFFFF, 0.35, 0xFFFFFF, 0.10)
    static let decoOnTint = alpha(0xFFFFFF, 0.40, 0xFFFFFF, 0.10)
    static let decoOnSky = alpha(0xFFFFFF, 0.45, 0xFFFFFF, 0.30)
    // Schwebende Navigation
    static let nav = color(0x121B5C, 0x1A2154)
    static let navy = Color(uiColor: hex(0x121B5C))
    static let sky = Color(uiColor: hex(0x55C3EE))
    /// Pause in der Dynamic Island, dort ist der Grund immer dunkel
    static let pause = Color(uiColor: hex(0xFFE9A8))
    // Schrift
    static let text = color(0x121B5C, 0xEEF6FB)
    static let muted = color(0x545C8A, 0xAEB6DC)
    // Bedienung
    static let accent = color(0x121B5C, 0x8AD6F5)
    static let primary = color(0x121B5C, 0xEEF6FB)
    static let onPrimary = color(0xFFFFFF, 0x121B5C)
    static let danger = color(0xB3261E, 0xFFB4AB)
    static let warn = color(0xFFE9A8, 0x4A3B0A)
    static let onWarn = color(0x4A3600, 0xFFE9A8)

    // Abstände und Rundungen
    static let screenPadding: CGFloat = 20
    static let gap: CGFloat = 14
    static let cardRadius: CGFloat = 26
    static let heroRadius: CGFloat = 34
    static let tileRadius: CGFloat = 18

    private static func hex(_ v: UInt32) -> UIColor {
        UIColor(red: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    private static func color(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? hex(dark) : hex(light) })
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
        let small = UIFont(name: "Outfit-SemiBold", size: 17) ?? .boldSystemFont(ofSize: 17)
        bar.largeTitleTextAttributes = [.font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: large, maximumPointSize: 40), .foregroundColor: ink]
        bar.titleTextAttributes = [.font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: small, maximumPointSize: 22), .foregroundColor: ink]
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
    var danger = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(17, .semibold))
            .foregroundStyle(danger ? Color.white : Theme.onPrimary)
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.horizontal, 16)
            .background(danger ? Color(red: 0.7, green: 0.15, blue: 0.12) : Theme.primary, in: Capsule())
            .opacity(enabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

struct SoftButton: ButtonStyle {
    var color = Theme.text

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(16, .semibold))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 14)
            .background(Theme.soft, in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

/// Karten und Kacheln, die man antippen kann.
struct PressableCard: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

extension View {
    func card(_ color: Color = Theme.surface, radius: CGFloat = Theme.cardRadius, padding: CGFloat = 18) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(color, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    /// Knopf, der beim Scrollen unten stehen bleibt.
    func bottomBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) { bar() }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background(Theme.background.opacity(0.96))
        }
    }

    /// Einheitliches Blatt: Hintergrund, Titel und „Fertig“/„Abbrechen“ links oben.
    func sheetTitle(_ title: String, cancel: String = "Abbrechen", onCancel: @escaping () -> Void) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(cancel, action: onCancel) }
            }
            .background(Theme.background.ignoresSafeArea())
    }
}

/// Überschrift mit kursivem Serifen-Wort, z. B. „Was *jetzt*?“.
struct SerifHeading: View {
    let before: String
    let serif: String
    var after = ""
    var size: CGFloat = 28

    var body: some View {
        (Text(before).font(.app(size, .bold, relativeTo: .title)) + Text(serif).font(.serif(size + 4)) + Text(after).font(.app(size, .bold, relativeTo: .title)))
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityLabel(before + serif + after)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Angeschnittener Kreis in einer Kartenecke, nur Schmuck. Mitte relativ zur Ecke verschoben.
struct Deco: ViewModifier {
    let size: CGFloat
    let color: Color
    let corner: Alignment
    let x: CGFloat
    let y: CGFloat

    func body(content: Content) -> some View {
        content.background(alignment: corner) {
            Circle().fill(color).frame(width: size, height: size).offset(x: x, y: y).accessibilityHidden(true)
        }
    }
}

extension View {
    func deco(_ size: CGFloat, _ color: Color, _ corner: Alignment = .topTrailing, x: CGFloat, y: CGFloat) -> some View {
        modifier(Deco(size: size, color: color, corner: corner, x: x, y: y))
    }
}

struct SectionHeader: View {
    let title: String
    var body: some View {
        Text(title)
            .font(.app(20, .bold, relativeTo: .title3))
            .foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

struct EmptyHint: View {
    let icon: String
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 34, weight: .medium)).foregroundStyle(Theme.sky).accessibilityHidden(true)
            Text(title).font(.app(19, .bold)).foregroundStyle(Theme.text)
            Text(text).font(.app(15)).foregroundStyle(Theme.muted)
        }
        .multilineTextAlignment(.center)
        .padding(28)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

struct Badge: View {
    let text: String
    var icon: String?
    var background = Theme.sky
    var color = Color(red: 0.07, green: 0.106, blue: 0.36)

    var body: some View {
        HStack(spacing: 5) {
            if let icon { Image(systemName: icon).font(.caption.weight(.semibold)) }
            Text(text)
        }
        .font(.app(13, .semibold, relativeTo: .footnote))
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(background, in: Capsule())
    }
}

/// Auswahl-Kapsel für Filter und Vorlagen.
struct Chip: View {
    let title: String
    var detail: String?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button {
            UISelectionFeedbackGenerator().selectionChanged()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.app(15, .semibold))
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
