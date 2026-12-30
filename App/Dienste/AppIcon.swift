import A31Core
import SwiftUI
import UIKit

/// App-Icon in den Farben des Themas. Die Fassungen erzeugt `scripts/theme-art.sh`.
/// iOS zeigt nach jedem Wechsel selbst einen Hinweis, deshalb nur, wenn sich wirklich etwas ändert.
@MainActor
enum AppIcon {
    /// `nil` ist das normale Icon, es gehört zum Standardthema
    private static func name(_ theme: AppTheme) -> String? { theme == .standard ? nil : "AppIcon-\(theme.rawValue)" }

    static func apply(_ theme: AppTheme) async {
        let app = UIApplication.shared
        guard app.supportsAlternateIcons, app.alternateIconName != name(theme) else { return }
        // Klappt es nicht, bleibt das alte Icon. Beim nächsten Öffnen folgt ein neuer Versuch.
        try? await app.setAlternateIconName(name(theme))
    }
}

/// Wechselt das Icon erst, wenn die App offen und entsperrt ist und niemand mehr Farben ausprobiert.
struct ThemedAppIcon: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase

    private struct Wish: Equatable {
        let theme: AppTheme
        let ready: Bool
    }

    func body(content: Content) -> some View {
        let wish = Wish(theme: Theme.current, ready: phase == .active && model.name != nil && !model.choosingTheme && !LockWindow.shared.isLocked)
        content.task(id: wish) {
            guard wish.ready, (try? await Task.sleep(for: .seconds(1))) != nil else { return }
            await AppIcon.apply(wish.theme)
        }
    }
}
