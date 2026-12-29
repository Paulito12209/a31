import LocalAuthentication
import SwiftUI
import UIKit

/// App-Sperre in einem eigenen Fenster: verdeckt auch offene Blätter und das Bild im App-Umschalter.
@MainActor
final class LockWindow {
    static let shared = LockWindow()
    final class Window: UIWindow {}

    private var window: Window?
    private var leftAt: Date?
    private var unlocked = false
    private var asking = false
    private let state = LockState()
    var isLocked: Bool { state.locked }

    private static let graceSeconds: TimeInterval = 30

    func update(phase: ScenePhase, model: AppModel) {
        guard model.reminder.appLock, model.name != nil else {
            unlocked = true
            hide()
            return
        }
        switch phase {
        case .active:
            if let leftAt, Date().timeIntervalSince(leftAt) > Self.graceSeconds { unlocked = false }
            leftAt = nil
            if unlocked {
                hide()
            } else {
                show(model)
                authenticate()
            }
        case .inactive:
            // Während Face ID ist die App kurz inaktiv, dann bleibt alles, wie es ist
            if !asking { show(model) }
        case .background:
            if leftAt == nil { leftAt = Date() }
            show(model)
        @unknown default:
            break
        }
    }

    func unlock() {
        unlocked = true
        hide()
    }

    private func show(_ model: AppModel) {
        state.canRetry = false
        guard window == nil, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let w = Window(windowScene: scene)
        w.windowLevel = .alert + 1
        w.overrideUserInterfaceStyle = model.appearance.style
        w.rootViewController = UIHostingController(rootView: LockView(state: state) { [weak self] in self?.authenticate() })
        w.isHidden = false
        window = w
        state.locked = true
    }

    private func hide() {
        window?.isHidden = true
        window = nil
        if state.locked { state.locked = false }
    }

    private func authenticate() {
        guard !asking else { return }
        asking = true
        state.canRetry = false
        Task {
            let ok = await Self.ask("A31 entsperren")
            asking = false
            if ok { unlock() } else { state.canRetry = true }
        }
    }

    /// Abfrage mitten in der App. Die Sperre bleibt dabei weg, obwohl die App kurz inaktiv ist.
    func confirm(_ reason: String) async -> Bool {
        guard !asking else { return false }
        asking = true
        defer { asking = false }
        return await Self.ask(reason)
    }

    /// Face ID oder Touch ID, sonst der Gerätecode. Ohne Gerätecode gibt es nichts zu prüfen.
    static func ask(_ reason: String) async -> Bool {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return true }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }

    static var deviceHasPasscode: Bool { LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) }
}

@MainActor
@Observable
final class LockState {
    var canRetry = false
    var locked = false
}

private struct LockView: View {
    let state: LockState
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Image("Logo").resizable().scaledToFit().frame(width: 76, height: 76).accessibilityHidden(true)
            if state.canRetry {
                Button("Entsperren", action: retry).buttonStyle(PrimaryButton()).frame(maxWidth: 240)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
    }
}
