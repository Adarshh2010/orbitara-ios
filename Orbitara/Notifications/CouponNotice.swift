import Foundation
import UserNotifications

/// One notification, once, when the reader's NEW15 coupon is about to end (Android:
/// notifications/CouponNotice.kt): "Your NEW15 coupon ends in 6 hours". The deadline is real, 48
/// hours after the account was made. It is placed between 12:00 and 21:00, so it never adds a
/// second note before noon, and it takes a slot in the shared daily budget (the delivery ledger
/// every local reminder uses), outside quiet hours, only while notifications are allowed, Pro is
/// not held and the store really offers NEW15 here. A tap opens Pro, where the reader applies the
/// coupon themself from the Coupons row.
@MainActor enum CouponNotice {
    static let code = "NEW15"
    private static let prefix = "orbitara.coupon.new15."

    nonisolated static func title(hours: Int) -> String { "Your \(code) coupon ends in \(hours) \(hours == 1 ? "hour" : "hours")" }
    nonisolated static func body() -> String { "15% off your first year of Orbitara Pro, for your first 48 hours only. Tap to use it." }

    private static func doneKey(_ account: String) -> String { "orbitara.coupon.new15.done." + account }

    /// Called each time the store's plans load. Where NEW15 is not offered (or Pro is held), a
    /// pending notice is taken back.
    static func arm(offered: Bool, createdAt: Date?, premium: Bool) async {
        let account = AuthService.shared.accountKey
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        guard offered, !premium, let createdAt else {
            cancel(pending)
            return
        }
        // Once delivered it is never sent again; one cleared before it fired is put back.
        let sentAt = UserDefaults.standard.double(forKey: doneKey(account))
        guard pending.isEmpty, sentAt == 0 || sentAt > Date.now.timeIntervalSince1970 else { return }
        let ends = createdAt.addingTimeInterval(Coupons.window)
        guard let fire = Coupons.noticeAt(endsAt: ends, now: .now) else { return }
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional, account == AuthService.shared.accountKey else { return }
        let settings = DailyLoopRuntime.record?.settings
        let cap = settings.map { $0.mode == .off ? 0 : $0.frequency.cap } ?? 2
        let calendar = Calendar.current
        let minute = calendar.component(.hour, from: fire) * 60 + calendar.component(.minute, from: fire)
        guard cap > 0, settings?.quietHours.blocks(minute: minute) != true else { return }
        let id = prefix + UUID().uuidString.lowercased()
        guard DailyLoopRuntime.deliveryLedger.reserve(id: id, fire: fire, limit: DailyLoopDeliveryLimit(calendar: calendar, cap: cap)) else { return }
        let hours = max(1, Int(ends.timeIntervalSince(fire) / 3600))
        let content = UNMutableNotificationContent()
        content.title = title(hours: hours)
        content.body = body()
        content.sound = .default
        content.userInfo = ["deepLink": "orbitara://pro"]
        let trigger = UNCalendarNotificationTrigger(dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire), repeats: false)
        do {
            try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            UserDefaults.standard.set(fire.timeIntervalSince1970, forKey: doneKey(account))
        } catch {
            DailyLoopRuntime.deliveryLedger.cancel([id], except: [])
        }
    }

    /// Pro bought: the coupon note has nothing left to say.
    static func cancelPending() async {
        let pending = await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        cancel(pending)
    }

    private static func cancel(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        DailyLoopRuntime.deliveryLedger.cancel(Set(ids), except: [])
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }
}
