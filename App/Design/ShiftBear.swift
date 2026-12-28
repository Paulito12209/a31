import A31Core
import SwiftUI

/// An der Oberkante des Stundenkästchens liegen das Kissen oder die Pfoten auf.
struct ShiftBear: View {
    let motif: Shift.Motif
    let season: BearSeason
    let color: BearColor

    var body: some View {
        Group {
            if motif == .dayOff {
                DayOffBear(season: season, color: color)
            } else {
                Image(.workingBear).resizable().scaledToFit().fur(color)
                    .overlay(alignment: .topTrailing) {
                        SeasonalDetail(season: season).frame(width: 20, height: 19)
                            .padding(.trailing, 6)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: symbol)
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(Theme.pause)
                            .frame(width: 30, height: 28)
                            .padding(.bottom, 11)
                    }
            }
        }
        .frame(width: motif == .dayOff ? 100 : 86, height: 56)
        .offset(y: motif == .dayOff ? -51 : -45)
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

    var body: some View {
        Group {
            if expanded && season == .christmas {
                // Ohne Uhrzeit ist neben dem Kissen Platz für den ganzen Baum.
                Color.clear.aspectRatio(2.5, contentMode: .fit)
                    .overlay {
                        GeometryReader { geo in
                            let width = geo.size.width
                            Image(.christmasTree).resizable().scaledToFit()
                                .frame(width: width * 0.44)
                                .offset(x: width * 0.56)
                            sleepingBear.frame(width: width * 0.71)
                        }
                    }
            } else if season.isWinter {
                sleepingBear
            } else {
                Image(.deckChair).resizable().scaledToFit()
                    .overlay { Image(.dayOffBear).resizable().fur(color) }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var sleepingBear: some View {
        Image(.winterQuilt).resizable().scaledToFit()
            .overlay { Image(.winterBear).resizable().fur(color) }
            .overlay {
                Image(.winterHat).resizable()
                    .hueRotation(.degrees(season == .christmas ? 0 : -145))
            }
    }
}

struct DayOffCloud: View {
    var body: some View {
        Image(systemName: "cloud.fill")
            .font(.system(size: 27))
            .foregroundStyle(Theme.onHero)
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
        case .christmas:
            EmptyView() // Die ganze Karte hat einen Weihnachtsbaum.
        case .winter:
            Image(systemName: "snowflake").resizable().scaledToFit().foregroundStyle(Theme.onHero)
        case .spring:
            Image(systemName: "camera.macro").resizable().scaledToFit().foregroundStyle(.pink, Theme.pause)
        case .summer:
            Image(systemName: "sun.max.fill").resizable().scaledToFit().foregroundStyle(Theme.pause)
        case .autumn:
            Image(systemName: "leaf.fill").resizable().scaledToFit().foregroundStyle(.orange)
        case .easter:
            Image(systemName: "hare.fill").resizable().scaledToFit().foregroundStyle(Theme.onHero)
        }
    }
}

extension View {
    @ViewBuilder func fur(_ color: BearColor) -> some View {
        switch color {
        case .sky: self
        case .white: saturation(0.18).contrast(1.45).brightness(0.08)
        case .mint: hueRotation(.degrees(-40))
        case .lilac: hueRotation(.degrees(65))
        }
    }
}

struct BearColorPicker: View {
    @Binding var selection: BearColor

    var body: some View {
        Picker("Bärenfarbe", selection: $selection) {
            ForEach(BearColor.allCases, id: \.self) { color in
                Text(label(color)).tag(color)
            }
        }
    }

    private func label(_ color: BearColor) -> String {
        switch color {
        case .sky: "Hellblau"
        case .white: "Weiß"
        case .mint: "Mint"
        case .lilac: "Flieder"
        }
    }
}
