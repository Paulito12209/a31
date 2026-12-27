import A31Core
import UserNotifications

/// Bringt die geplanten Mitteilungen auf den Stand der Schichten. Alles lokal, ohne Push-Server.
@MainActor
final class ReminderCenter {
    static let shared = ReminderCenter()
    private let center = UNUserNotificationCenter.current()
    private var running: Task<Void, Never>?

    /// Immer nur ein Abgleich gleichzeitig, der letzte Stand gewinnt.
    func reconcile(shifts: [Shift], setting: ReminderSetting) {
        let previous = running
        previous?.cancel()
        running = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
            let pending = await center.pendingNotificationRequests()
            let existing = pending.map { r in
                Reminders.Scheduled(
                    id: r.identifier,
                    fireAt: (r.content.userInfo["fireAt"] as? Double).map(Date.init(timeIntervalSince1970:)),
                    asAlarm: r.content.interruptionLevel == .timeSensitive
                )
            }
            let plan = Reminders.plan(shifts: shifts, existing: existing, setting: setting, now: Date())
            guard !Task.isCancelled else { return }
            if !plan.cancel.isEmpty { center.removePendingNotificationRequests(withIdentifiers: plan.cancel) }
            guard await isAllowed() else { return }
            for r in plan.schedule {
                guard !Task.isCancelled else { return }
                let content = UNMutableNotificationContent()
                content.title = "Schicht"
                content.body = r.body
                content.sound = .default
                content.interruptionLevel = r.asAlarm ? .timeSensitive : .active
                content.userInfo = ["fireAt": r.fireAt.timeIntervalSince1970]
                let parts = Dates.calendar.dateComponents([.year, .month, .day, .hour, .minute, .timeZone], from: r.fireAt)
                let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
                try? await center.add(UNNotificationRequest(identifier: r.id, content: content, trigger: trigger))
            }
        }
    }

    func status() async -> UNAuthorizationStatus { await center.notificationSettings().authorizationStatus }

    func isAllowed() async -> Bool {
        let s = await status()
        return s == .authorized || s == .provisional || s == .ephemeral
    }

    /// Fragt nur, wenn iOS noch nie gefragt hat.
    @discardableResult
    func askIfNeeded() async -> Bool {
        if await status() == .notDetermined {
            return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        }
        return await isAllowed()
    }

    func cancelAll() {
        running?.cancel()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }
}
