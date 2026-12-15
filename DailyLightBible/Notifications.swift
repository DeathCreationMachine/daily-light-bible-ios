import Foundation
import UserNotifications

@MainActor
enum NotificationManager {
    static func requestAuthorization() {
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// Schedules the morning verse + evening prayer local notifications with
    /// separate toggles/times. Content is refreshed on each launch and
    /// whenever settings change.
    static func reschedule(store: LightStore) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["morning-verse", "evening-prayer"])

        if store.morningEnabled {
            let ref = BibleData.shared.dailyVerse()
            let content = UNMutableNotificationContent()
            content.title = "Daily Light Bible"
            content.body = "\(BibleData.shared.refLabel(ref)) — \(BibleData.shared.verseText(ref))"
            content.sound = .default
            var comps = DateComponents()
            comps.hour = store.morningHour
            comps.minute = store.morningMinute
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            center.add(UNNotificationRequest(identifier: "morning-verse", content: content, trigger: trigger))
        }
        if store.eveningEnabled {
            let content = UNMutableNotificationContent()
            content.title = "Evening prayer"
            content.body = "End the day in peace — a short prayer and a psalm for the night are waiting."
            content.sound = .default
            var comps = DateComponents()
            comps.hour = store.eveningHour
            comps.minute = store.eveningMinute
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            center.add(UNNotificationRequest(identifier: "evening-prayer", content: content, trigger: trigger))
        }
    }
}
