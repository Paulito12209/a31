import A31Core
import ActivityKit
import Foundation

/// Countdown in der Dynamic Island und auf dem Sperrbildschirm, zwei Stunden vor der Schicht.
/// Ab iOS 26 plant die App ihn voraus. Davor erscheint er, wenn die App in dieser Zeit geöffnet wird.
@MainActor
final class CountdownCenter {
    static let shared = CountdownCenter()

    private var running: Task<Void, Never>?

    /// Schichten, deren Countdown schon einmal lief. Wer ihn wegwischt, soll ihn nicht sofort wieder sehen.
    private let shownFile = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("countdown.json")

    private struct Shown: Codable {
        /// Ändert sich mit jedem Update. iOS beendet dabei laufende Countdowns, dann darf er wiederkommen.
        var install: String
        var shifts: [ShiftTime]
    }

    /// Solange gestempelt wird, ersetzt die Zeiterfassung den Countdown.
    func sync(_ shifts: [ShiftTime], tracking: Bool) {
        let previous = running
        running = Task {
            await previous?.value
            await apply(shifts, tracking: tracking)
        }
    }

    private func apply(_ shifts: [ShiftTime], tracking: Bool) async {
        let plan = ShiftCountdown.plan(shifts, now: Date()).filter { !tracking || $0.showAt != nil }
        var present: [ShiftTime] = []
        for activity in Activity<ShiftAttributes>.activities where activity.activityState != .dismissed {
            let shift = activity.attributes.shift
            if activity.activityState != .ended, plan.contains(where: { $0.shift == shift }), !present.contains(shift) {
                present.append(shift)
            } else {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        var shown = loadShown().filter { s in plan.contains { $0.shift == s } }
        for item in plan where !present.contains(item.shift) {
            if item.showAt == nil, shown.contains(item.shift) { continue }
            // Scheitert es (App im Hintergrund, zu viele geplant), holt der nächste Aufruf es nach
            guard request(item) else { break }
            present.append(item.shift)
        }
        shown = plan.map(\.shift).filter { shown.contains($0) || present.contains($0) }
        try? JSONEncoder().encode(Shown(install: Bundle.main.bundlePath, shifts: shown)).write(to: shownFile, options: .atomic)
    }

    private func request(_ item: ShiftCountdown.Plan) -> Bool {
        let attributes = ShiftAttributes(shift: item.shift)
        // Ab Schichtbeginn gilt der Inhalt als veraltet, dann wechselt die Anzeige auf „läuft“
        let content = ActivityContent(state: ShiftAttributes.ContentState(), staleDate: item.shift.start)
        do {
            if let showAt = item.showAt {
                guard #available(iOS 26.0, *) else { return false }
                // Ohne Ton: dafür gibt es die Erinnerung
                let alert = AlertConfiguration(title: "Nächste Schicht", body: "Beginn um \(Dates.time(item.shift.start)) Uhr", sound: .named("stille.caf"))
                _ = try Activity.request(attributes: attributes, content: content, pushType: nil, style: .standard, alertConfiguration: alert, start: showAt)
            } else {
                _ = try Activity.request(attributes: attributes, content: content, pushType: nil)
            }
            return true
        } catch {
            return false
        }
    }

    private func loadShown() -> [ShiftTime] {
        guard let data = try? Data(contentsOf: shownFile), let shown = try? JSONDecoder().decode(Shown.self, from: data),
              shown.install == Bundle.main.bundlePath else { return [] }
        return shown.shifts
    }
}
