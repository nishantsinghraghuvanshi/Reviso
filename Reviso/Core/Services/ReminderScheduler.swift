import Foundation
import UserNotifications

/// The daily revision reminder. The setting existed before but nothing was ever scheduled.
enum ReminderScheduler {
    static let identifier = "reviso.daily-revision"

    /// Pure: the request for a given time of day. The text carries no count, which would be stale by the time it fires.
    static func request(at time: Date, calendar: Calendar = .current) -> UNNotificationRequest {
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        let content = UNMutableNotificationContent()
        content.title = "Time to revise"
        content.body = "Your topics are ready. A few minutes now keeps them from fading."
        content.sound = .default
        return UNNotificationRequest(identifier: identifier, content: content,
                                     trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: true))
    }

    /// Call when the setting changes and when Home appears. Asks permission only the first time reminders are on,
    /// and only schedules when the student allowed notifications.
    static func refresh(enabled: Bool, time: Date) {
        let center = UNUserNotificationCenter.current()
        guard enabled else { center.removePendingNotificationRequests(withIdentifiers: [identifier]); return }
        center.getNotificationSettings { settings in
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                center.add(request(at: time))
            case .notDetermined:
                center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                    if granted { center.add(request(at: time)) }
                }
            default:
                break
            }
        }
    }
}
