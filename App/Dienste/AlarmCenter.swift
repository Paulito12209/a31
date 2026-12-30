import A31Core
import AlarmKit
import SwiftUI

/// Stellt vor jeder Schicht einen echten iOS-Wecker. Er klingelt auch bei „Stumm“ und „Nicht stören“.
/// Gibt es ab iOS 26, davor bleibt es bei der Mitteilung.
@MainActor
final class AlarmCenter {
    static let shared = AlarmCenter()
    private var running: Task<Void, Never>?

    static var isSupported: Bool { if #available(iOS 26.0, *) { true } else { false } }

    var isDenied: Bool {
        if #available(iOS 26.0, *) { AlarmManager.shared.authorizationState == .denied } else { false }
    }

    /// Fragt nur, wenn iOS noch nie gefragt hat.
    func askIfNeeded() async -> Bool {
        guard #available(iOS 26.0, *) else { return false }
        let manager = AlarmManager.shared
        if manager.authorizationState == .notDetermined { return (try? await manager.requestAuthorization()) == .authorized }
        return manager.authorizationState == .authorized
    }

    /// Immer nur ein Abgleich gleichzeitig, der letzte Stand gewinnt.
    func reconcile(shifts: [Shift], setting: ReminderSetting) {
        guard #available(iOS 26.0, *) else { return }
        let previous = running
        previous?.cancel()
        running = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
            await apply(shifts: shifts, setting: setting)
        }
    }

    func cancelAll() { reconcile(shifts: [], setting: ReminderSetting()) }

    @available(iOS 26.0, *)
    private func apply(shifts: [Shift], setting: ReminderSetting) async {
        let manager = AlarmManager.shared
        guard manager.authorizationState == .authorized, let alarms = try? manager.alarms else { return }
        // Was gerade klingelt, stoppt nur der Nutzer
        let plan = Wakeups.plan(shifts: shifts, existing: alarms.filter { $0.state == .scheduled }.map(\.id), setting: setting, now: Date())
        for id in plan.cancel { try? manager.cancel(id: id) }
        for wakeup in plan.schedule {
            guard !Task.isCancelled else { return }
            let attributes = AlarmAttributes<NoMetadata>(presentation: AlarmPresentation(alert: Self.alert(wakeup.title)), tintColor: Theme.sky)
            // Scheitert es (zu viele Wecker), sind die nächsten Schichten schon gestellt. Der nächste Abgleich holt den Rest nach.
            guard (try? await manager.schedule(id: wakeup.id, configuration: .alarm(schedule: .fixed(wakeup.fireAt), attributes: attributes))) != nil else { return }
        }
    }

    @available(iOS 26.0, *)
    private static func alert(_ title: String) -> AlarmPresentation.Alert {
        let title = LocalizedStringResource(stringLiteral: title)
        if #available(iOS 26.1, *) { return .init(title: title) }
        return .init(title: title, stopButton: AlarmButton(text: "Stopp", textColor: .white, systemImageName: "stop.fill"))
    }
}

@available(iOS 26.0, *)
private nonisolated struct NoMetadata: AlarmMetadata {}
