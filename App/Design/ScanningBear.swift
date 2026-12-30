import A31Core
import SwiftUI

struct ScanningBear: View {
    /// `nil`: ohne Bär, nur ein Zeichen
    let color: BearColor?

    var body: some View {
        if let color {
            bear(color)
        } else {
            Image(systemName: "doc.text.viewfinder").font(.system(size: 60, weight: .medium)).foregroundStyle(Theme.text)
                .frame(maxHeight: .infinity)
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
