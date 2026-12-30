import SwiftUI

/// Kalenderblatt in den Farben des Themas, für Start und App-Sperre.
struct AppLogo: View {
    var body: some View {
        Image.themed("Logo").resizable().scaledToFit().frame(width: 76, height: 76).accessibilityHidden(true)
    }
}

/// Startbild. Das Startbild von iOS ist fest und kennt das Thema nicht, darum zeigt es nur den Hintergrund
/// und das Logo kommt von hier.
struct Splash: ViewModifier {
    @State private var visible = true

    func body(content: Content) -> some View {
        content
            .overlay {
                if visible {
                    AppLogo()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Theme.background.ignoresSafeArea())
                        .transition(.opacity)
                }
            }
            .task {
                try? await Task.sleep(for: .seconds(0.6))
                withAnimation(.easeOut(duration: 0.3)) { visible = false }
            }
    }
}
