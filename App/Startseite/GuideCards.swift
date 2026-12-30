import A31Core
import SwiftUI

/// Kurze Anleitung zum seitlichen Durchwischen: erst Navigation und Einstellungen, dann jede Seite.
struct GuideCards: View {
    enum Topic: CaseIterable, Hashable {
        case navigation, settings, home, plans, times, log
    }

    private struct Step: Identifiable {
        let icon: String
        let name: String
        let text: String
        var id: String { name }
    }

    @State private var current: Topic? = .navigation

    var body: some View {
        VStack(spacing: 14) {
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(Topic.allCases, id: \.self) { topic in
                        card(topic).containerRelativeFrame(.horizontal)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, Theme.screenPadding, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $current)
            .scrollIndicators(.hidden)
            .sensoryFeedback(.selection, trigger: current)
            dots
        }
    }

    private var dots: some View {
        HStack(spacing: 0) {
            ForEach(Topic.allCases, id: \.self) { topic in
                let active = topic == current
                Button { withAnimation(.smooth) { current = topic } } label: {
                    Capsule().fill(active ? Theme.primary : Theme.border)
                        .frame(width: active ? 22 : 8, height: 8)
                        .padding(.horizontal, 4).frame(height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Self.title(topic).joined())
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .animation(.snappy, value: current)
    }

    private func card(_ topic: Topic) -> some View {
        let title = Self.title(topic)
        return VStack(alignment: .leading, spacing: 0) {
            GuideArt(topic: topic)
                .frame(maxWidth: .infinity).frame(height: 176)
                .deco(150, Theme.decoOnTint, x: 46, y: -56)
                .background(Theme.tint)
                .clipped()
            VStack(alignment: .leading, spacing: 16) {
                SerifHeading(before: title[0], serif: title[1])
                ForEach(Self.steps(topic)) { step in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: step.icon).font(.system(size: 17, weight: .medium))
                            .frame(width: 40, height: 40).background(Theme.soft, in: Circle())
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(step.name).font(.app(16, .bold))
                            Text(step.text).font(.app(15)).foregroundStyle(Theme.muted)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .foregroundStyle(Theme.text)
            .padding(20)
        }
        // Alle Karten so hoch wie die höchste
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
    }

    private static func title(_ topic: Topic) -> [String] {
        switch topic {
        case .navigation: ["Navi", "gation"]
        case .settings: ["Ein", "stellungen"]
        case .home: ["Start", "seite"]
        case .plans: ["Schicht", "pläne"]
        case .times: ["Zeit", "erfassung"]
        case .log: ["Log", "buch"]
        }
    }

    private static func steps(_ topic: Topic) -> [Step] {
        switch topic {
        case .navigation: [
            Step(icon: "hand.tap", name: "Leiste unten", text: "Wechselt die Seite. Noch einmal antippen: zurück nach oben."),
            Step(icon: "plus", name: "Plus", text: "Legt an, was zur Seite passt: Schicht, Plan oder Eintrag. Bei „Zeiterfassung“ ist es der Startknopf."),
            Step(icon: "square.grid.2x2", name: "Mehr", text: "Hier liegt alles, was nicht in der Leiste steht."),
            Step(icon: "pin", name: "Anpinnen", text: "Unter „Mehr“ die Stecknadel antippen: Die Seite kommt in die Leiste. Lange drücken: Reihenfolge ändern."),
        ]
        case .settings: [
            Step(icon: "gearshape", name: "Öffnen", text: "Zahnrad oben rechts antippen. Oder ganz oben kräftig nach unten ziehen, bis es klickt."),
            Step(icon: "bell", name: "Erinnerung", text: "Wie lange vor der Schicht, auf Wunsch auch bei „Nicht stören“."),
            Step(icon: "paintpalette", name: "Aussehen", text: "Hell oder dunkel, Farbthema, Maskottchen und Namen in der Leiste."),
            Step(icon: "iphone.and.arrow.forward", name: "Neues iPhone", text: "„Auf neues iPhone umziehen“: Datei an dich senden, dort öffnen und mit A31 teilen."),
        ]
        case .home: [
            Step(icon: "hand.draw", name: "Blättern", text: "Bei der Uhrzeit wischen: ein Tag. Bei den Wochentagen wischen: eine Woche."),
            Step(icon: "circle.grid.2x1", name: "Punkte unter den Tagen", text: "Voller Punkt: Schicht. Heller Kreis: Eintrag im Logbuch."),
            Step(icon: "pencil", name: "Stimmt nicht?", text: "Mit dem Stift Zeit ändern, frei oder krank eintragen. Dein Eintrag gilt vor dem Plan."),
            Step(icon: "arrow.uturn.backward", name: "Zurück zu heute", text: "Unten auf „Zurück zu heute“ tippen, wenn du weitergeblättert hast."),
        ]
        case .plans: [
            Step(icon: "camera.viewfinder", name: "Plan scannen", text: "Fotografieren, Foto oder Datei wählen. Die App findet deine Zeile, du prüfst und übernimmst."),
            Step(icon: "person.text.rectangle", name: "Falscher Name?", text: "In den Einstellungen so schreiben wie im Plan. Oder nach dem Scannen deine Zeile antippen."),
            Step(icon: "eye.slash", name: "Namen verdeckt", text: "Auf aufgehobenen Plänen siehst du nur deinen Namen. Das Auge blendet die anderen ein."),
            Step(icon: "square.and.arrow.up", name: "Bild aus WhatsApp", text: "Bild teilen, A31 wählen, dann scannen oder ins Logbuch legen."),
        ]
        case .times: [
            Step(icon: "play.fill", name: "Starten", text: "Auf der Startseite, oder bei „Zeiterfassung“ unten rechts. Die App fragt immer erst nach."),
            Step(icon: "pause.fill", name: "Pause und Feierabend", text: "Pausieren, fortsetzen und beenden mit den runden Knöpfen."),
            Step(icon: "clock.arrow.circlepath", name: "Vergessen?", text: "Bei „Zeiterfassung“ auf „Zeiten nachtragen“. Zum Ändern einen Eintrag antippen."),
            Step(icon: "lock.iphone", name: "Immer im Blick", text: "Die laufende Zeit steht auch auf dem Sperrbildschirm."),
        ]
        case .log: [
            Step(icon: "square.and.pencil", name: "Neuer Eintrag", text: "Notizen, Checklisten und Fotos, nur für dich auf diesem iPhone."),
            Step(icon: "magnifyingglass", name: "Wiederfinden", text: "Unten suchen oder sortieren, oben nach Bild und Text filtern."),
            Step(icon: "trash", name: "Löschen", text: "Eintrag in der Liste lange drücken."),
            Step(icon: "square.and.arrow.up", name: "Teilen", text: "Eintrag öffnen und den Text oben rechts teilen."),
        ]
        }
    }
}

/// Kleines Bild der Seite oben auf der Karte, aus denselben Formen und Farben wie die App.
private struct GuideArt: View {
    @Environment(AppModel.self) private var model
    let topic: GuideCards.Topic

    var body: some View {
        Group {
            switch topic {
            case .navigation: navigation
            case .settings: settings
            case .home: home
            case .plans: ScanningBear(color: model.mascot, centered: true).padding(.vertical, 14)
            case .times: times
            case .log: log
            }
        }
        .dynamicTypeSize(.large) // Bild, wächst nicht mit der Schrift
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func icon(_ tab: AppTab, size: CGFloat) -> some View {
        TabIcon(tab: tab).stroke(style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)).frame(width: size, height: size)
    }

    private func round(_ symbol: String, _ size: CGFloat, ink: Color, fill: Color) -> some View {
        Image(systemName: symbol).font(.system(size: size * 0.4, weight: .semibold)).foregroundStyle(ink)
            .frame(width: size, height: size).background(fill, in: Circle())
    }

    private var navigation: some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "pin.fill").font(.system(size: 14, weight: .semibold))
                icon(.log, size: 20)
            }
            .foregroundStyle(Theme.navy)
            .padding(.horizontal, 14).frame(height: 40)
            .background(Theme.sky, in: Capsule())
            .rotationEffect(.degrees(-5))
            .offset(x: 22)
            HStack(spacing: 8) {
                HStack(spacing: 2) {
                    ForEach([AppTab.home, .plans, .log, .more], id: \.self) { tab in
                        VStack(spacing: 2) {
                            icon(tab, size: model.showsTabNames ? 17 : 21)
                            if model.showsTabNames { Text(tab.shortTitle).font(.app(10, .semibold)).lineLimit(1).fixedSize() }
                        }
                        .foregroundStyle(tab == .home ? Theme.navy : .white)
                        .frame(width: 50, height: 46)
                        .background(tab == .home ? Theme.navActive : .clear, in: Capsule())
                    }
                }
                .padding(5)
                .background(Theme.nav, in: Capsule())
                round("plus", 56, ink: .white, fill: Theme.nav)
            }
            .shadow(color: Theme.navy.opacity(0.2), radius: 8, y: 4)
        }
    }

    private var settings: some View {
        HStack(spacing: 22) {
            VStack(spacing: 8) {
                round("gearshape.fill", 78, ink: Theme.text, fill: Theme.surface)
                Image(systemName: "chevron.compact.down").font(.system(size: 26, weight: .semibold)).foregroundStyle(Theme.text)
            }
            VStack(spacing: 10) {
                HStack {
                    Image(systemName: "bell.fill").font(.system(size: 15))
                    Spacer()
                    Capsule().fill(Theme.nav).frame(width: 42, height: 25)
                        .overlay(alignment: .trailing) { Circle().fill(.white).padding(3) }
                }
                Theme.border.frame(height: 1)
                HStack(spacing: 7) {
                    ForEach([AppTheme.blue, .red, .yellow, .green], id: \.self) { theme in
                        Circle().fill(Theme.sample(theme).pastel).frame(width: 24, height: 24)
                            .overlay { Circle().strokeBorder(Theme.sample(theme).ink.opacity(0.35), lineWidth: 1) }
                    }
                }
            }
            .foregroundStyle(Theme.text)
            .padding(14).frame(width: 148)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private var home: some View {
        VStack(spacing: 12) {
            Text("06:00–14:00").font(.app(38, .bold)).monospacedDigit().foregroundStyle(Theme.text)
            HStack(spacing: 6) {
                ForEach(Array(["Mo", "Di", "Mi", "Do", "Fr"].enumerated()), id: \.offset) { i, name in
                    let today = i == 2
                    VStack(spacing: 2) {
                        Text(name).font(.app(11, .medium))
                        Text("\(i + 4)").font(.app(16, .bold))
                        ZStack {
                            if i == 3 { Circle().strokeBorder(Theme.sky, lineWidth: 1.6) } else if i != 1 { Circle().fill(today ? Theme.onPrimary : Theme.text) }
                        }
                        .frame(width: 6, height: 6)
                    }
                    .foregroundStyle(today ? Theme.onPrimary : Theme.text)
                    .frame(width: 44, height: 68)
                    .background(today ? Theme.primary : Theme.surface, in: Capsule())
                }
            }
        }
    }

    private var times: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Circle().fill(Theme.sky).frame(width: 8, height: 8)
                Text("Arbeit läuft").font(.app(13, .medium))
                Spacer()
                icon(.times, size: 22)
            }
            HStack(spacing: 8) {
                Text("3:24:10").font(.app(32, .bold)).monospacedDigit()
                Spacer()
                round("pause.fill", 42, ink: Theme.navy, fill: .white)
                round("stop.fill", 42, ink: .white, fill: Theme.heroTile)
            }
        }
        .foregroundStyle(Theme.onHero)
        .padding(18).frame(width: 268)
        .background(Theme.hero, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: Theme.navy.opacity(0.2), radius: 8, y: 4)
    }

    private var log: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.sky)
                .frame(width: 104, height: 116)
                .overlay { Image(systemName: "photo").font(.system(size: 32, weight: .medium)).foregroundStyle(Theme.navy) }
                .rotationEffect(.degrees(-8)).offset(x: -70, y: 2)
            VStack(alignment: .leading, spacing: 11) {
                Capsule().fill(Theme.text).frame(width: 74, height: 8)
                ForEach(0..<3) { i in
                    HStack(spacing: 8) {
                        Image(systemName: i < 2 ? "checkmark.circle.fill" : "circle").font(.system(size: 16, weight: .medium))
                        Capsule().fill(Theme.border).frame(width: [76, 58, 68][i], height: 7)
                    }
                }
            }
            .foregroundStyle(Theme.text)
            .padding(18)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: Theme.navy.opacity(0.15), radius: 8, y: 4)
            .rotationEffect(.degrees(4)).offset(x: 34)
        }
    }
}
