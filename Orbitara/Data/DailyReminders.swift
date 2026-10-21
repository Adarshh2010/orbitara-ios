import Foundation
import UserNotifications

/// The daily reminders (Android: notifications/DailyNotificationManager.kt, same names, times and
/// defaults). iOS schedules them on the phone: the next seven days are planned each time the app
/// opens, so the morning reminder carries that day's real headline once the app has it (Today
/// fetches tomorrow's reading ahead), and the night one carries that day's journal question.
enum DailyReminders {
    struct Slot: Identifiable, Hashable {
        let id: String
        let title: String
        let detail: String
        let hour: Int
        let minute: Int
        let defaultOn: Bool
    }

    static let slots = [
        Slot(id: "morning", title: "Morning reading", detail: "Today's chart and the transit that matters most", hour: 8, minute: 0, defaultOn: true),
        Slot(id: "night", title: "Night reflection", detail: "A journal nudge before the day ends", hour: 21, minute: 0, defaultOn: false),
    ]

    private static let prefix = "orbitara.daily."

    static func isOn(_ slot: Slot) -> Bool {
        UserDefaults.standard.object(forKey: prefix + slot.id) as? Bool ?? slot.defaultOn
    }

    static func set(_ slot: Slot, on: Bool) {
        UserDefaults.standard.set(on, forKey: prefix + slot.id)
    }

    /// Replaces every planned reminder with the next seven days of the slots that are on. Does
    /// nothing until the reader has allowed notifications.
    static func reschedule(profile: UserProfile?) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional,
              let profile, (1 ... 12).contains(profile.birthMonth), (1 ... 31).contains(profile.birthDay)
        else { return }
        let sign = SunSign.name(month: profile.birthMonth, day: profile.birthDay)
        let calendar = Calendar.current
        let now = Date()

        for offset in 0 ..< 7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) else { continue }
            for slot in slots where isOn(slot) {
                guard let fire = calendar.date(bySettingHour: slot.hour, minute: slot.minute, second: 0, of: day), fire > now else { continue }
                let content = UNMutableNotificationContent()
                switch slot.id {
                case "morning":
                    let headline = DailyHoroscopeService.cached(sign: sign, date: DailyHoroscopeService.dateKey(day))?.headline ?? ""
                    content.title = headline.isEmpty ? "Your reading for today" : "\(sign) · today"
                    content.body = headline.isEmpty ? "Today's chart and the transit that matters most." : TodayText.sentenceCase(headline)
                default:
                    content.title = "Before you sleep"
                    content.body = JournalPrompts.forDate(day)
                }
                content.sound = .default
                content.threadIdentifier = slot.id
                let trigger = UNCalendarNotificationTrigger(dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire), repeats: false)
                let request = UNNotificationRequest(identifier: "\(prefix)\(slot.id).\(DailyHoroscopeService.dateKey(day))", content: content, trigger: trigger)
                try? await center.add(request)
            }
        }
    }
}
