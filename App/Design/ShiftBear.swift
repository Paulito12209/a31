import A31Core
import SwiftUI

struct ShiftBear: View {
    let motif: Shift.Motif
    let day: DayKey
    let color: BearColor

    var body: some View {
        Group {
            if motif == .dayOff {
                Image(.deckChair).resizable().scaledToFit()
                    .overlay { Image(.dayOffBear).resizable().fur(color) }
            } else {
                Image(.workingBear).resizable().scaledToFit().fur(color)
                    .overlay(alignment: .topTrailing) {
                        SeasonalDetail(season: .on(day)).frame(width: 20, height: 19)
                            .padding(.trailing, 6)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: symbol)
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(Theme.pause)
                            .frame(width: 30, height: 28)
                            .padding(.bottom, 7)
                    }
            }
        }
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
            Image(systemName: "tree.fill").resizable().scaledToFit()
                .foregroundStyle(Color(red: 0.52, green: 0.89, blue: 0.79))
                .padding(.top, 3)
                .overlay {
                    GeometryReader { geo in
                        let w = geo.size.width
                        let h = geo.size.height
                        Image(systemName: "star.fill").resizable().scaledToFit()
                            .foregroundStyle(Theme.pause).frame(width: w * 0.32)
                            .position(x: w / 2, y: h * 0.15)
                        ForEach(0..<3) { i in
                            Circle().fill(i == 1 ? Theme.pause : Theme.onHero)
                                .frame(width: w * 0.11, height: w * 0.11)
                                .position(x: w * [0.46, 0.59, 0.39][i], y: h * [0.42, 0.56, 0.7][i])
                        }
                    }
                }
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

private extension View {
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
