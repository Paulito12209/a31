import A31Core
import ActivityKit
import UIKit

/// Laufende Arbeit und Pause in der Dynamic Island und auf dem Sperrbildschirm.
@MainActor
final class TrackingCenter {
    static let shared = TrackingCenter()

    private var running: Task<Void, Never>?
    /// Zuletzt gezeigter Stand. Wer die Anzeige wegwischt, sieht sie erst beim nächsten Stempeln wieder.
    private let shownFile = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("zeiterfassung.json")

    private struct Shown: Codable {
        /// Ändert sich mit jedem Update, iOS beendet dabei laufende Anzeigen
        var install = Bundle.main.bundlePath
        var display: TrackingDisplay
    }

    /// iOS nimmt eine Anzeige nach acht Stunden weg. Ab hier wird sie bei geöffneter App durch eine frische ersetzt.
    private static let renewAfter = 4 * Dates.hour
    /// So lange bleibt die Tagessumme in der Dynamic Island
    private static let doneSeconds = 20

    func sync(_ state: TrackingState, plannedEnd: Date?) {
        let previous = running
        running = Task {
            await previous?.value
            await apply(state, plannedEnd: plannedEnd)
        }
    }

    private func apply(_ state: TrackingState, plannedEnd: Date?) async {
        let now = Date()
        let all = Activity<TrackingAttributes>.activities
        let live = all.filter { $0.activityState == .active || $0.activityState == .stale }
        guard let display = TrackingDisplay.running(state, plannedEnd: plannedEnd, now: now) else {
            if let done = TrackingDisplay.finished(state, now: now), let activity = live.first {
                if activity.content.state != done { await finish(activity, done) }
            } else {
                for activity in all where activity.activityState != .dismissed { await activity.end(nil, dismissalPolicy: .immediate) }
            }
            try? FileManager.default.removeItem(at: shownFile)
            return
        }

        let content = ActivityContent(state: display, staleDate: nil, relevanceScore: 100)
        if let activity = live.first, activity.content.state.phase != .done, now.timeIntervalSince(activity.attributes.createdAt) < Self.renewAfter {
            if activity.content.state != display { await activity.update(content) }
            for extra in live.dropFirst() { await extra.end(nil, dismissalPolicy: .immediate) }
            remember(display)
            return
        }
        // Weggewischt: erst beim nächsten Stempeln wieder zeigen. Von iOS beendet: gleich erneuern.
        let endedBySystem = all.contains { $0.activityState == .ended }
        if live.isEmpty, !endedBySystem, lastShown() == display { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled,
              (try? Activity.request(attributes: TrackingAttributes(createdAt: now), content: content, pushType: nil)) != nil else { return }
        for old in all where old.activityState != .dismissed { await old.end(nil, dismissalPolicy: .immediate) }
        remember(display)
    }

    /// Zeigt kurz die Summe und räumt danach auf, auch wenn die App inzwischen im Hintergrund ist.
    private func finish(_ activity: Activity<TrackingAttributes>, _ done: TrackingDisplay) async {
        let content = ActivityContent(state: done, staleDate: nil)
        await activity.update(content)
        let background = UIApplication.shared.beginBackgroundTask()
        Task {
            try? await Task.sleep(for: .seconds(Self.doneSeconds))
            await activity.end(content, dismissalPolicy: .after(Date().addingTimeInterval(10 * Dates.minute)))
            UIApplication.shared.endBackgroundTask(background)
        }
    }

    private func remember(_ display: TrackingDisplay) {
        try? JSONEncoder().encode(Shown(display: display)).write(to: shownFile, options: .atomic)
    }

    private func lastShown() -> TrackingDisplay? {
        guard let data = try? Data(contentsOf: shownFile), let shown = try? JSONDecoder().decode(Shown.self, from: data),
              shown.install == Bundle.main.bundlePath else { return nil }
        return shown.display
    }
}
