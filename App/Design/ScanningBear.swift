import A31Core
import SwiftUI

struct ScanningBear: View {
    let color: BearColor

    var body: some View {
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
