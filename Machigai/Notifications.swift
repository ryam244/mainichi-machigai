import Foundation
import UserNotifications

enum NotificationManager {
    /// Ask for permission only after the first clear (spec), then schedule.
    static func requestAfterFirstClear(settings: SettingsStore, store: Store) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { s in
            if s.authorizationStatus == .notDetermined {
                center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                    if granted { schedule(settings: settings, store: store) }
                }
            } else if s.authorizationStatus == .authorized {
                schedule(settings: settings, store: store)
            }
        }
    }

    static func reschedule(settings: SettingsStore) {
        // Called from settings changes; store-dependent skipping happens in schedule().
        NotificationCenter.default.post(name: .machigaiRescheduleNotifications, object: nil)
    }

    /// Rolling 7-day schedule at the configured time; skips days already completed.
    static func schedule(settings: SettingsStore, store: Store) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard settings.notifyOn else { return }
        center.getNotificationSettings { s in
            guard s.authorizationStatus == .authorized || s.authorizationStatus == .provisional else { return }
            let cal = DateUtil.calendar
            for offset in 0..<7 {
                guard let day = cal.date(byAdding: .day, value: offset, to: Date()) else { continue }
                let key = DateUtil.key(day)
                if store.record(for: key).completed { continue }
                var comps = cal.dateComponents([.year, .month, .day], from: day)
                comps.hour = settings.notifyMinutes / 60
                comps.minute = settings.notifyMinutes % 60
                comps.second = 0
                guard let fire = cal.date(from: comps), fire > Date() else { continue }
                let content = UNMutableNotificationContent()
                content.title = "毎日間違い探し"
                content.body = "今日の5問が待っています"
                content.sound = .default
                let trigger = UNCalendarNotificationTrigger(dateMatching: cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire), repeats: false)
                let req = UNNotificationRequest(identifier: "daily-\(key)", content: content, trigger: trigger)
                center.add(req)
            }
        }
    }
}

extension Notification.Name {
    static let machigaiRescheduleNotifications = Notification.Name("machigaiRescheduleNotifications")
}
