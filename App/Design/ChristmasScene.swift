import A31Core
import SwiftUI

/// Festschmuck zum Tag: Weihnachtsbaum, Silvesteruhr oder das neue Jahr. Füllt die Breite, immer 4 zu 3.
struct FestiveScene: View {
    let season: BearSeason
    let year: Int

    var body: some View {
        Image(season == .newYearsEve ? .newYearsEve : season == .newYear ? .newYear : .christmasTree)
            .resizable().aspectRatio(4 / 3, contentMode: .fit)
            .overlay {
                if season == .newYear {
                    GeometryReader { g in
                        let w = g.size.width
                        Text(verbatim: "\(year)").font(.app(w * 0.33, .bold))
                            .foregroundStyle(Theme.onDay)
                            .shadow(color: Theme.day, radius: w * 0.012)
                            .position(x: w * 0.5, y: w * 0.385)
                        Text("Happy New Year").font(.app(w * 0.098, .bold))
                            .foregroundStyle(Theme.navy)
                            .position(x: w * 0.5, y: w * 0.595)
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
    /// Silvester und Neujahr: buntes Konfetti statt Schnee
    var confetti = false
    @State private var visible = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: reduceMotion || !visible || scenePhase != .active)) { timeline in
            snow(at: reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate)
        }
        .onScrollVisibilityChange(threshold: 0.1) { visible = $0 }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func snow(at time: TimeInterval) -> some View {
        Canvas { context, size in
            let flake = context.resolve(Image(systemName: "snowflake"))
            for index in 0..<38 {
                // Feste Startpositionen halten die Flocken beim Blättern auf ihrer Bahn.
                let phase = Double(index) * 2.4
                let speed = Double(8 + index % 9)
                let y = (time * speed + Double(index * 47)).truncatingRemainder(dividingBy: size.height + 16) - 8
                let x = size.width * Double((index * 37) % 101) / 100 + 6 * sin(phase + time * 0.7)
                let diameter: CGFloat = index.isMultiple(of: 6) ? 9 : CGFloat(2 + index % 3)
                let rect = CGRect(x: x, y: y, width: diameter, height: diameter)
                let fade = min(1, max(0, (y - clear) / 30))
                // Weiß auf Hellblau braucht mehr Deckkraft
                context.opacity = (0.52 - 0.32 * fade) * (0.8 + 0.2 * sin(phase + time)) * (scheme == .dark ? 1 : 1.7)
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

/// Hält auch lange Tagesnamen und Notizen vor dem Baumschmuck lesbar.
struct SnowTextBackground: View {
    var body: some View {
        Theme.day.padding(-5).blur(radius: 5)
    }
}
