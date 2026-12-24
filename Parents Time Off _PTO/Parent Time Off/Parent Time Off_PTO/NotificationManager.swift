//
//  NotificationManager.swift
//  MyApp
//
//  Created by Tracie Webster  on 12/23/26.
//

import Foundation
import UserNotifications

/// What a reminder needs to know about an accepted request.
struct ReminderInfo: Hashable, Sendable {
    /// Unique per request, used to name its scheduled reminders.
    let key: String
    let name: String
    let start: Date
    let end: Date
    let acceptedBy: String
}

/// Posts notifications for new PTO requests, responses and messages, and
/// schedules reminders for accepted requests.
///
/// These are local notifications on this device. There's no server or account
/// syncing yet, so nothing is delivered to other people's phones. When that
/// exists, calls to `notify` can be replaced with real push notifications.
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = NotificationManager()

    /// `@AppStorage` key for the on/off switch on the Profile tab.
    static let enabledKey = "notificationsEnabled"

    private static let reminderPrefix = "reminder-"

    private let center = UNUserNotificationCenter.current()

    /// Notifications are on unless the user turned them off.
    private var isEnabled: Bool {
        UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true
    }

    /// Call once at launch so banners can show while the app is open.
    func configure() {
        center.delegate = self
    }

    /// Asks the system for permission to show notifications.
    @discardableResult
    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// True when notifications are allowed, asking for permission first if it
    /// hasn't been asked yet.
    private func ensureAuthorized() async -> Bool {
        var settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            guard await requestAuthorization() else { return false }
            settings = await center.notificationSettings()
        }
        return settings.authorizationStatus == .authorized
            || settings.authorizationStatus == .provisional
    }

    // MARK: - Immediate notifications

    /// Shows a notification right away. Does nothing when notifications are off
    /// or not allowed.
    func notify(title: String, body: String) {
        guard isEnabled else { return }

        Task {
            guard await ensureAuthorized() else { return }

            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default

            let request = UNNotificationRequest(
                identifier: UUID().uuidString,
                content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
            )
            try? await center.add(request)
        }
    }

    // MARK: - Reminders for accepted requests

    /// Makes the scheduled reminders match the accepted requests: 3 days before,
    /// the day before, and the day of. Reminders for requests that are no longer
    /// accepted (declined, cleared or deleted) are removed. Safe to call whenever
    /// the accepted requests change.
    func syncReminders(_ requests: [ReminderInfo]) {
        Task {
            // Start clean, then add back what's still needed.
            let pending = await center.pendingNotificationRequests()
            let stale = pending.map(\.identifier).filter { $0.hasPrefix(Self.reminderPrefix) }
            center.removePendingNotificationRequests(withIdentifiers: stale)

            // Only ask for permission when there's actually a reminder to schedule,
            // not just because some requests were accepted.
            let upcoming = requests.flatMap { reminders(for: $0) }
            guard isEnabled, !upcoming.isEmpty, await ensureAuthorized() else { return }

            for reminder in upcoming {
                try? await center.add(reminder)
            }
        }
    }

    /// The reminders for one request, skipping any time that has already passed.
    private func reminders(for info: ReminderInfo) -> [UNNotificationRequest] {
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: info.start)

        // (days before, what the reminder says)
        let schedule: [(daysBefore: Int, when: String)] = [
            (3, "In 3 days"),
            (1, "Tomorrow"),
            (0, "Today")
        ]

        return schedule.compactMap { daysBefore, when in
            guard
                let day = calendar.date(byAdding: .day, value: -daysBefore, to: startOfDay),
                var fireDate = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day)
            else { return nil }

            // For early starts on the day itself, remind an hour before instead.
            if daysBefore == 0 {
                fireDate = min(fireDate, info.start.addingTimeInterval(-3600))
            }
            guard fireDate > .now else { return nil }

            let content = UNMutableNotificationContent()
            content.title = "PTO reminder · \(info.name)"
            content.body = "\(when): \(info.start.formatted(date: .abbreviated, time: .shortened)) – \(info.end.formatted(date: .omitted, time: .shortened)). Accepted by \(info.acceptedBy)."
            content.sound = .default

            let components = calendar.dateComponents(
                [.year, .month, .day, .hour, .minute],
                from: fireDate
            )
            return UNNotificationRequest(
                identifier: "\(Self.reminderPrefix)\(info.key)-\(daysBefore)d",
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            )
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    /// Show the banner even when the app is in the foreground.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
