import A31Core
import SwiftUI

/// Unten an eine Kante setzen: Kissen oder Pfoten liegen dort auf, der Rest hängt darüber.
struct ShiftBear: View {
    let motif: Shift.Motif
    let season: BearSeason
    let color: BearColor
    private static let scale: CGFloat = 1.75
    private var scale: CGFloat { Self.scale }
    static func width(_ motif: Shift.Motif?) -> CGFloat { (motif == .dayOff ? 94 : 86) * scale }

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
        .frame(width: Self.width(motif), height: (motif == .dayOff ? 53 : 56) * scale)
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

    /// Breite des großen Bären an Festtagen, der Rest gehört dem Festschmuck
    static let festiveShare: CGFloat = 0.59

    var body: some View {
        Group {
            if !expanded {
                sleepingBear
            } else if season.isWinter {
                sleepingBear.frame(maxWidth: 300)
                    .overhanging(15 / 180)
            } else {
                Image.themed("DeckChair").resizable().scaledToFit()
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
                Image.themed("WinterQuilt").resizable().scaledToFit()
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
        case .white: saturation(0.05).contrast(1.45).brightness(0.08)
        case .red: hueRotation(.degrees(155))
        case .orange: hueRotation(.degrees(-175)).saturation(1.2)
        case .yellow: hueRotation(.degrees(-153)).saturation(1.35).brightness(0.07)
        case .mint: hueRotation(.degrees(-65))
        case .lilac: hueRotation(.degrees(65))
        case .beige: hueRotation(.degrees(-165)).saturation(0.4).brightness(0.04)
        }
    }
}

extension BearColor {
    var label: String {
        switch self {
        case .white: "Weiß"
        case .sky: "Blau"
        case .red: "Rot"
        case .yellow: "Gelb"
        case .orange: "Orange"
        case .mint: "Grün"
        case .lilac: "Violett"
        case .beige: "Beige"
        }
    }
}
