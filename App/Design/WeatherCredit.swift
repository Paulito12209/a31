import SwiftUI

/// „ Weather“ mit Link, Pflicht bei Apples Wetterdienst.
struct WeatherCredit: View {
    var body: some View {
        Link(destination: WeatherCenter.legal) {
            Text("Wetterdaten: \u{F8FF} Weather").font(.app(13, relativeTo: .footnote)).foregroundStyle(Theme.muted).underline()
        }
        .accessibilityLabel("Wetterdaten von Apple Weather, Quellen anzeigen")
    }
}
