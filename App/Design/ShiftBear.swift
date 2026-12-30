import A31Core
import SwiftUI

/// Unten an eine Kante setzen: Kissen oder Pfoten liegen dort auf, der Rest hängt darüber.
struct ShiftBear: View {
    let motif: Shift.Motif
    let season: BearSeason
    let color: BearColor
    private static let scale: CGFloat = 1.5
    static let width: CGFloat = 94 * scale
    private var scale: CGFloat { Self.scale }

    var body: some View {
        Group {
            if motif == .dayOff {
                DayOffBear(season: season, color: color)
            } else {
                Image(.workingBear).resizable().scaledToFit().fur(color)
                    .overlay(alignment: .topTrailing) {
                        SeasonalDetail(season: season).frame(width: 20 * scale, height: 19 * scale)
                            .padding(.trailing, 6 * scale)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: symbol)
                            .font(.system(size: 21 * scale, weight: .semibold))
                            .foregroundStyle(Theme.dayMotif)
                            .frame(width: 30 * scale, height: 28 * scale)
                            .padding(.bottom, 11 * scale)
                    }
            }
        }
        // Die Liegefläche im Schlafmotiv liegt bei y = 156 von 180.
        .frame(width: (motif == .dayOff ? 94 : 86) * scale, height: (motif == .dayOff ? 53 : 56) * scale)
        .overhanging(motif == .dayOff ? 24 / 180 : 11 / 56)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var symbol: String {
        switch motif {
        case .morning: "cup.and.saucer.fill"
        case .daytime: "briefcase.fill"
        case .night: "moon.stars.fill"
        case .dayOff: "sun.max.fill"
        }
    }
}

struct DayOffBear: View {
    let season: BearSeason
    let color: BearColor
    var expanded = false
    /// Jahr des Tages, für die Jahreszahl an Neujahr
    var year = 0

    var body: some View {
        Group {
            if !expanded {
                sleepingBear
            } else if season.isFestive {
                Color.clear.aspectRatio(2.5, contentMode: .fit)
                    .overlay {
                        GeometryReader { geo in
                            let width = geo.size.width
                            FestiveScene(season: season, year: year)
                                // „Happy New Year“ etwas schmaler, sonst liegt die Decke auf der Schrift
                                .frame(width: width * (season == .newYear ? 0.42 : 0.48))
                                .offset(x: width * (season == .newYear ? 0.615 : 0.56), y: width * (season == .newYear ? 0.075 : 0.03))
                            sleepingBear
                                .frame(width: width * 0.66)
                                .offset(y: width * 0.06)
                        }
                    }
                    .overhanging(0.045)
            } else if season == .winter {
                sleepingBear.frame(maxWidth: 300)
                    .overhanging(15 / 180)
            } else {
                Image(.deckChair).resizable().scaledToFit()
                    .overlay { Image(.dayOffBear).resizable().fur(color) }
                    .frame(maxWidth: 300)
                    .overhanging(12 / 180)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var sleepingBear: some View {
        Group {
            if season.isWinter {
                Image(.winterQuilt).resizable().scaledToFit()
            } else {
                Image(.curledBear).resizable().scaledToFit().fur(color)
            }
        }
        .overlay { Image(.winterBear).resizable().fur(color) }
        .overlay { Image(.drapedPaw).resizable().fur(color) } // Pfote hängt über die Kante
        .overlay {
            if season.isTurnOfYear {
                Image(.partyHat).resizable()
            } else if season.isWinter {
                Image(.winterHat).resizable()
                    .hueRotation(.degrees(season == .christmas ? 0 : -145))
            }
        }
    }
}

struct DayOffCloud: View {
    var body: some View {
        Image(systemName: "cloud.fill")
            .font(.system(size: 27))
            .foregroundStyle(.white)
            .frame(width: 46, height: 46)
            .padding(12)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct SeasonalDetail: View {
    let season: BearSeason

    var body: some View {
        switch season {
        case .christmas, .newYearsEve, .newYear:
            EmptyView() // Die ganze Karte hat Festschmuck.
        case .winter:
            Image(systemName: "snowflake").resizable().scaledToFit().foregroundStyle(Theme.onDay)
        case .spring:
            Image(systemName: "camera.macro").resizable().scaledToFit().foregroundStyle(.pink, Theme.sunny)
        case .summer:
            Image(systemName: "sun.max.fill").resizable().scaledToFit().foregroundStyle(Theme.sunny)
        case .autumn:
            Image(systemName: "leaf.fill").resizable().scaledToFit().foregroundStyle(.orange)
        case .easter:
            Image(systemName: "hare.fill").resizable().scaledToFit().foregroundStyle(Theme.onDay)
        }
    }
}

extension View {
    /// Schiebt das Bild um diesen Anteil seiner Höhe unter die Kante, an der es liegt.
    fileprivate func overhanging(_ share: CGFloat) -> some View {
        visualEffect { content, g in content.offset(y: g.size.height * share) }
    }

    @ViewBuilder func fur(_ color: BearColor) -> some View {
        switch color {
        case .sky: self
        case .white: saturation(0.18).contrast(1.45).brightness(0.08)
        case .mint: hueRotation(.degrees(-40))
        case .lilac: hueRotation(.degrees(65))
        }
    }
}

extension BearColor {
    var label: String {
        switch self {
        case .sky: "Hellblau"
        case .white: "Weiß"
        case .mint: "Mint"
        case .lilac: "Flieder"
        }
    }
}
