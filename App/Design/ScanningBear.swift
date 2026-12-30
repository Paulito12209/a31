import A31Core
import SwiftUI

/// Handy, das den Plan scannt, gehalten von den Tatzen des Bären.
struct ScanningBear: View {
    /// `nil`: dasselbe Handy ohne Tatzen
    let color: BearColor?
    /// Das Handy steht im Bild rechts, weil links ein Arm liegt. Ohne Tatzen auf Wunsch in die Mitte rücken.
    var centered = false

    var body: some View {
        if let color {
            bear(color)
        } else {
            Image(.scanPhone).resizable().scaledToFit()
                .visualEffect { [centered] content, g in content.offset(x: centered ? -g.size.width * 43 / 280 : 0) }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func bear(_ color: BearColor) -> some View {
        Image(.scanningBear)
            .resizable()
            .scaledToFit()
            .fur(color)
            // Das Raster bleibt auch bei weißem Fell kontrastreich.
            .overlay { Image(.scanPhone).resizable() }
            .overlay { Image(.scanPaws).resizable().fur(color) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
