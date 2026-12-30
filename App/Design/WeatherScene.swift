import A31Core
import SwiftUI

/// Wetter hinter der Schrift: Wolken, Nebel, Regen, Gewitter, Schnee oder Sterne. Sonne und Mond zeichnet `SkyDisc`.
/// Gehört zu App und Widget.
struct WeatherScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    let look: WeatherLook
    let night: Bool
    /// Bis hier fällt es kräftig, darunter zurückhaltend hinter der Schrift
    var clear: CGFloat = 85
    /// Aus, solange die Seite nicht zu sehen ist
    var running = true
    /// Festes Bild fürs Widget, dort erlaubt iOS keine laufende Bewegung
    var still = false
    @State private var visible = false
    private var frozen: Bool { reduceMotion || still }

    var body: some View {
        ZStack {
            if still {
                Canvas { context, size in draw(at: 40, in: context, size) }
            } else {
                TimelineView(.animation(minimumInterval: look == .rain || look == .storm ? 1 / 30 : 1 / 20, paused: reduceMotion || !running || !visible || scenePhase != .active)) { timeline in
                    Canvas { context, size in
                        draw(at: reduceMotion ? 40 : timeline.date.timeIntervalSinceReferenceDate, in: context, size)
                    }
                }
            }
            if look == .snow { Snowfall(clear: clear, running: running, heavy: true, still: still) }
        }
        .onScrollVisibilityChange(threshold: 0.1) { visible = $0 }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(at time: TimeInterval, in context: GraphicsContext, _ size: CGSize) {
        switch look {
        case .clear: if night { stars(time, context, size) }
        case .partly:
            if night { stars(time, context, size) }
            clouds(3, Theme.cloud, time, context, size)
        case .cloudy: clouds(7, Theme.cloud, time, context, size)
        case .fog: fog(time, context, size)
        case .rain:
            clouds(6, Theme.rainCloud, time, context, size)
            rain(56, time, context, size)
        case .storm:
            clouds(8, Theme.rainCloud, time, context, size)
            lightning(time, context, size)
            rain(90, time, context, size)
        case .snow: clouds(5, Theme.cloud, time, context, size)
        }
    }

    private func clouds(_ count: Int, _ color: Color, _ time: TimeInterval, _ context: GraphicsContext, _ size: CGSize) {
        var cloud = context.resolve(Image(systemName: "cloud.fill"))
        cloud.shading = .color(color)
        for index in 0..<count {
            let width = Double(84 + (index * 37) % 70), height = width * 0.68
            let track = size.width + width
            let start = track * (Double(index) / Double(count) + 0.12)
            let x = (start + time * Double(3 + index % 3)).truncatingRemainder(dividingBy: track) - width
            let y = clear * 0.42 + Double((index * 29) % 64) - height * 0.35 + 2 * sin(time * 0.4 + Double(index))
            context.draw(cloud, in: CGRect(x: x, y: y, width: width, height: height))
        }
    }

    private func fog(_ time: TimeInterval, _ context: GraphicsContext, _ size: CGSize) {
        let mist = Theme.mist
        let deep = min(size.height, clear * 2.6)
        context.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: deep)),
                     with: .linearGradient(Gradient(colors: [mist, mist.opacity(0.7), mist.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: deep)))
        for index in 0..<6 {
            let width = size.width * (0.8 + 0.12 * Double(index % 3)), height = Double(24 + (index * 11) % 18)
            let x = size.width * (Double((index * 41) % 100) / 100 - 0.4) + 34 * sin(time * 0.16 + Double(index) * 1.7)
            let y = clear * 0.4 + Double(index) * deep * 0.12
            let band = CGRect(x: x, y: y, width: width, height: height)
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: 9))
                layer.fill(Path(roundedRect: band, cornerRadius: height / 2), with: .linearGradient(Gradient(colors: [mist.opacity(0), mist, mist.opacity(0)]), startPoint: CGPoint(x: band.minX, y: 0), endPoint: CGPoint(x: band.maxX, y: 0)))
            }
        }
    }

    private func rain(_ count: Int, _ time: TimeInterval, _ context: GraphicsContext, _ size: CGSize) {
        let slant = look == .storm ? 0.28 : 0.14
        let track = size.height + 40, wide = size.width + track * slant
        for index in 0..<count {
            var context = context
            let length = Double(11 + index % 8)
            let speed = Double(300 + (index * 53) % 140)
            let y = (time * speed + Double(index * 97)).truncatingRemainder(dividingBy: track) - 20
            let x = wide * Double((index * 61) % 127) / 126 - y * slant
            context.opacity = 0.75 - 0.45 * min(1, max(0, (y - clear) / 40))
            var drop = Path()
            drop.move(to: CGPoint(x: x, y: y))
            drop.addLine(to: CGPoint(x: x - length * slant, y: y + length))
            context.stroke(drop, with: .color(Theme.rain), style: StrokeStyle(lineWidth: index % 3 == 0 ? 2 : 1.4, lineCap: .round))
        }
    }

    /// Alle elf Sekunden ein weiches Aufleuchten, bewusst selten und nie grell.
    private func lightning(_ time: TimeInterval, _ context: GraphicsContext, _ size: CGSize) {
        let phase = time.truncatingRemainder(dividingBy: 11), strength = frozen ? 1 : max(0, 1 - phase / 0.9)
        guard strength > 0 else { return }
        var context = context
        if !frozen {
            context.opacity = 0.45 * strength
            let deep = clear * 1.6 // endet über der Schrift, sonst zeichnet sich ihr ruhiger Grund ab
            context.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: deep)),
                         with: .linearGradient(Gradient(colors: [.white, .white.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: deep)))
        }
        context.opacity = strength
        var bolt = context.resolve(Image(systemName: "bolt.fill"))
        bolt.shading = .color(Theme.sunny)
        let side = [0.56, 0.7, 0.44][Int(time / 11) % 3]
        context.draw(bolt, in: CGRect(x: size.width * side, y: clear * 0.86, width: 26, height: 38))
    }

    private func stars(_ time: TimeInterval, _ context: GraphicsContext, _ size: CGSize) {
        var star = context.resolve(Image(systemName: "sparkle"))
        star.shading = .color(Theme.sunny)
        for index in 0..<26 {
            var context = context
            let y = 14 + (size.height - 30) * (Double(index) * 0.5698).truncatingRemainder(dividingBy: 1) // gleichmäßig verstreut
            let x = size.width * (Double(index) * 0.7549 + 0.1).truncatingRemainder(dividingBy: 1)
            if x > size.width * 0.55, y < clear * 2.4 { continue } // dort steht der Mond
            let side = Double(6 + (index * 7) % 6)
            context.opacity = (0.5 + 0.4 * sin(time * 0.9 + Double(index) * 2.1)) * (y > clear * 1.6 ? 0.5 : 1)
            context.draw(star, in: CGRect(x: x, y: y, width: side, height: side))
        }
    }
}

/// Der angeschnittene Kreis hinter dem Zahnrad: tags die Sonne, nachts der Mond.
/// Bei klarem Himmel leuchtet er zusätzlich, hinter Wolken und Regen bleibt er blass.
struct SkyDisc: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    /// Echtes Wetter, `nil`: nicht eingeschaltet oder nicht geladen
    let weather: HomeWeather?
    /// Gilt nur ohne echtes Wetter
    let night: Bool
    var running = true
    /// Festes Bild fürs Widget
    var still = false
    static let size: CGFloat = 200

    /// Sonne oder Mond sind zu sehen, das Zahnrad steht also auf hellem Grund
    static func isLit(_ weather: HomeWeather?) -> Bool { weather?.look.showsSky ?? true }

    var body: some View {
        ZStack {
            if Self.isLit(weather) {
                if weather?.night ?? night { moon } else { sun }
            } else {
                Circle().fill(Theme.decoOnDay)
            }
        }
        .frame(width: Self.size, height: Self.size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var sun: some View {
        if still {
            sun(breath: 0)
        } else {
            TimelineView(.animation(minimumInterval: 1 / 20, paused: weather == nil || reduceMotion || !running || scenePhase != .active)) { timeline in
                sun(breath: reduceMotion ? 0 : sin(timeline.date.timeIntervalSinceReferenceDate * 0.9))
            }
        }
    }

    private func sun(breath: Double) -> some View {
        ZStack {
            if weather != nil {
                Circle().fill(Theme.sun.opacity(0.22)).scaleEffect(1.55 + 0.06 * breath)
                Circle().fill(Theme.sun.opacity(0.32)).scaleEffect(1.27 + 0.035 * breath)
            }
            Circle().fill(Theme.sun)
        }
    }

    private var moon: some View {
        ZStack {
            if weather != nil { Circle().fill(Theme.moon.opacity(0.18)).scaleEffect(1.25) }
            Circle().fill(Theme.moon)
            // Krater unten links, dort ist er zu sehen
            crater(30, -58, 34)
            crater(18, -16, 72)
            crater(13, -34, 58)
        }
    }

    private func crater(_ size: CGFloat, _ x: CGFloat, _ y: CGFloat) -> some View {
        Circle().fill(Theme.crater).frame(width: size, height: size).offset(x: x, y: y)
    }
}

extension WeatherLook {
    var label: String {
        switch self {
        case .clear: "Sonne"
        case .partly: "Leicht bewölkt"
        case .cloudy: "Wolken"
        case .fog: "Nebel"
        case .rain: "Regen"
        case .storm: "Gewitter"
        case .snow: "Schnee"
        }
    }
}

extension HomeWeather {
    var label: String { look == .clear && night ? "Klare Nacht" : look.label }
}
