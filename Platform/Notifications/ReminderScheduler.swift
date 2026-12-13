import Foundation
import UserNotifications

/// Local notifications only. No server, no push entitlement.
final class ReminderScheduler {
    private let center = UNUserNotificationCenter.current()
    private let identifier = "mandarinloop.daily-reminder"

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound])
        } catch {
            return false
        }
    }

    func scheduleDaily(hour: Int) async {
        let status = await authorizationStatus()
        guard status == .authorized || status == .provisional else { return }
        center.removePendingNotificationRequests(withIdentifiers: [identifier])

        let content = UNMutableNotificationContent()
        content.title = "A few minutes of Mandarin?"
        content.body = "Your saved words are ready for a quick review."
        content.sound = .default

        var components = DateComponents()
        components.hour = min(max(hour, 0), 23)
        components.minute = 0
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        try? await center.add(request)
    }

    func cancel() {
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
    }
}
