import Foundation
import UserNotifications

@MainActor
enum NotificationManager {
    static func requestAuthorization() {
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    private static let morningIDs = (0..<7).map { "morning-verse-\($0)" }
    private static let eveningIDs = (0..<7).map { "evening-prayer-\($0)" }
    private static let rescueID = "streak-rescue"

    /// Schedules the next 7 days of morning verses (each day's actual
    /// verse — a single repeating trigger would repeat today's verse
    /// forever), evening prayer reminders, and a gentle same-day
    /// streak-rescue reminder when a streak of 2+ is at risk.
    /// Refreshed on launch, on settings/language change, and whenever
    /// activity is recorded (so the rescue reminder clears itself).
    static func reschedule(store: LightStore) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(
            withIdentifiers: morningIDs + eveningIDs + [rescueID, "morning-verse", "evening-prayer"])

        let cal = Calendar.current
        for offset in 0..<7 {
            guard let day = cal.date(byAdding: .day, value: offset, to: Date()) else { continue }

            if store.morningEnabled,
               let fire = cal.date(bySettingHour: store.morningHour,
                                   minute: store.morningMinute, second: 0, of: day),
               fire > Date() {
                let ref = BibleData.shared.dailyVerse(day)
                let content = UNMutableNotificationContent()
                content.title = "Daily Light Bible"
                content.body = "\(BibleData.shared.refLabel(ref)) — \(BibleData.shared.verseText(ref))"
                content.sound = .default
                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                center.add(UNNotificationRequest(
                    identifier: morningIDs[offset], content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
            }

            if store.eveningEnabled,
               let fire = cal.date(bySettingHour: store.eveningHour,
                                   minute: store.eveningMinute, second: 0, of: day),
               fire > Date() {
                let content = UNMutableNotificationContent()
                content.title = L10n.current.t("Evening prayer")
                content.body = L10n.current.t("End the day in peace — a short prayer and a psalm for the night are waiting.")
                content.sound = .default
                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                center.add(UNNotificationRequest(
                    identifier: eveningIDs[offset], content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
            }
        }

        // Streak rescue: only when a real streak exists, today is still
        // empty, and the evening is still ahead. One gentle nudge, no guilt.
        let todayDone = store.activityDates.contains(LightStore.dayKey())
        if store.streakVisible, store.streak >= 2, !todayDone,
           let fire = cal.date(bySettingHour: 19, minute: 30, second: 0, of: Date()),
           fire > Date() {
            let content = UNMutableNotificationContent()
            content.title = L10n.current.t("Keep your streak alive")
            content.body = L10n.current.t("A gentle minute in the Word keeps today in your streak.")
            content.sound = .default
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            center.add(UNNotificationRequest(
                identifier: rescueID, content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }
    }
}
