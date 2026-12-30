import A31Core
import SwiftUI

/// Festschmuck zum Tag: Weihnachtsbaum, Silvesteruhr oder das neue Jahr. Füllt die Breite, immer 4 zu 3.
struct FestiveScene: View {
    let season: BearSeason
    let year: Int

    /// Abstand der Bildmitte zur Standfläche, als Anteil der Breite: Boden bei y = 134 von 144
    static let standing: CGFloat = (134 - 72) / 192

    var body: some View {
        Image(season == .newYearsEve ? .newYearsEve : season == .newYear ? .newYear : .christmasTree)
            .resizable().aspectRatio(4 / 3, contentMode: .fit)
            .overlay {
                if season == .newYear {
                    GeometryReader { g in
                        let w = g.size.width
                        Text(verbatim: "\(year)").font(.app(w * 0.24, .bold))
                            .foregroundStyle(Theme.onDay)
                            .shadow(color: Theme.day, radius: w * 0.012)
                            .position(x: w * 0.49, y: w * 0.36)
                        Text("Happy New Year").font(.app(w * 0.105, .bold))
                            .foregroundStyle(Theme.navy)
                            .position(x: w * 0.5, y: w * 0.592)
                    }
                    .lineLimit(1)
                    .dynamicTypeSize(.large) // gehört zum Bild
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct Snowfall: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var scheme
    /// Bis hier fallen die Flocken kräftig, darunter zurückhaltend hinter der Schrift
    let clear: CGFloat
    /// Neujahr: buntes Konfetti statt Schnee
    var confetti = false
    var running = true
    /// Es schneit wirklich: mehr und größere Flocken als beim Winterschmuck
    var heavy = false
    @State private var visible = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: reduceMotion || !running || !visible || scenePhase != .active)) { timeline in
            snow(at: reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate)
        }
        .onScrollVisibilityChange(threshold: 0.1) { visible = $0 }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func snow(at time: TimeInterval) -> some View {
        Canvas { context, size in
            let flake = context.resolve(Image(systemName: "snowflake"))
            for index in 0..<(heavy ? 72 : 38) {
                // Feste Startpositionen halten die Flocken beim Blättern auf ihrer Bahn.
                let phase = Double(index) * 2.4
                let speed = Double(8 + index % 9)
                let y = (time * speed + Double(index * 47)).truncatingRemainder(dividingBy: size.height + 16) - 8
                let x = size.width * Double((index * 37) % 101) / 100 + 6 * sin(phase + time * 0.7)
                let diameter: CGFloat = (index.isMultiple(of: 6) ? 9 : CGFloat(2 + index % 3)) * (heavy ? 1.5 : 1)
                let rect = CGRect(x: x, y: y, width: diameter, height: diameter)
                let fade = min(1, max(0, (y - clear) / 30))
                // Weiß auf Hellblau braucht mehr Deckkraft
                context.opacity = (heavy ? 0.85 - 0.35 * fade : 0.52 - 0.32 * fade) * (0.8 + 0.2 * sin(phase + time)) * (scheme == .dark ? 1 : 1.7)
                if index.isMultiple(of: 6) {
                    if confetti { continue }
                    context.draw(flake, in: rect)
                } else {
                    let paper = CGRect(x: x, y: y, width: 3.5, height: 5)
                    context.fill(confetti ? Path(roundedRect: paper, cornerRadius: 1) : Path(ellipseIn: rect),
                                 with: .color(confetti ? Theme.confetti[index % Theme.confetti.count] : .white))
                }
            }
        }
        .foregroundStyle(.white)
    }
}

/// Silvester: Raketen steigen auf und platzen oben, hinter der Schrift.
struct Fireworks: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false

    /// Fünf Startplätze, nacheinander immer weit auseinander
    private static let lanes = [0.80, 0.42, 0.92, 0.60, 0.22]
    private static let period = 4.0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || !visible || scenePhase != .active)) { timeline in
            // Ohne Bewegung: ein ruhiges Bild mit offenen Sternen
            sky(at: reduceMotion ? 2.4 : timeline.date.timeIntervalSinceReferenceDate)
        }
        .onScrollVisibilityChange(threshold: 0.1) { visible = $0 }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func sky(at time: TimeInterval) -> some View {
        Canvas { context, size in
            for slot in Self.lanes.indices {
                let t = time / Self.period + Double(slot) / Double(Self.lanes.count)
                let round = Int(t.rounded(.down)), phase = t - t.rounded(.down)
                // Jede Runde ein anderer Platz, aber ohne Zufall: gleiche Zeit, gleiches Bild
                let seed = (round &* 31 &+ slot &* 17) & 1023
                let x = size.width * (Self.lanes[slot] + 0.10 * (Double((seed &* 37) % 101) / 100 - 0.5))
                let top = 34 + Double((seed &* 53) % 101) * 1.1
                let color = Theme.confetti[seed % 3]
                var context = context
                if x < size.width * 0.66 { context.opacity = 0.5 } // hinter dem Gruß zurückhaltend
                if phase < 0.4 {
                    rise(phase / 0.4, x: x, top: top, bottom: size.height, color: color, in: context)
                } else {
                    burst((phase - 0.4) / 0.6, at: CGPoint(x: x, y: top), radius: 30 + Double(seed % 4) * 6,
                          colors: (color, Theme.confetti[(seed + 1) % 3]), in: context)
                }
            }
        }
    }

    private func rise(_ p: Double, x: Double, top: Double, bottom: Double, color: Color, in context: GraphicsContext) {
        let y = bottom + (top - bottom) * (1 - (1 - p) * (1 - p)) // wird nach oben langsamer
        var trail = Path()
        trail.move(to: CGPoint(x: x, y: y))
        trail.addLine(to: CGPoint(x: x, y: min(bottom, y + 26 * (1 - p) + 6)))
        context.stroke(trail, with: .color(color.opacity(0.45)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        context.fill(Path(ellipseIn: CGRect(x: x - 2.5, y: y - 2.5, width: 5, height: 5)), with: .color(color))
    }

    private func burst(_ p: Double, at center: CGPoint, radius: Double, colors: (Color, Color), in context: GraphicsContext) {
        var context = context
        context.opacity *= min(1, (1 - p) * 1.6)
        let open = 1 - pow(1 - p, 3)
        for ray in 0..<14 {
            let angle = 2 * Double.pi * Double(ray) / 14
            let reach = radius * open * (ray.isMultiple(of: 2) ? 1 : 0.7)
            let drop = 10 * p * p // die Funken sinken am Ende
            func point(_ share: Double) -> CGPoint {
                CGPoint(x: center.x + cos(angle) * reach * share, y: center.y + sin(angle) * reach * share + drop)
            }
            let color = ray.isMultiple(of: 2) ? colors.0 : colors.1
            var line = Path()
            line.move(to: point(0.35 + 0.4 * p))
            line.addLine(to: point(0.82))
            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            let tip = point(1)
            context.fill(Path(ellipseIn: CGRect(x: tip.x - 1.8, y: tip.y - 1.8, width: 3.6, height: 3.6)), with: .color(color))
        }
    }
}

/// Hält auch lange Tagesnamen und Notizen vor dem Baumschmuck lesbar.
struct SnowTextBackground: View {
    var body: some View {
        Theme.day.padding(-5).blur(radius: 5)
    }
}
