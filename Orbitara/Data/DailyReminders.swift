import Foundation
import CryptoKit
import UserNotifications

struct DailyLoopQueuedRequest {
    let request: UNNotificationRequest
    let fire: Date
    let limit: DailyLoopDeliveryLimit
    let observed: [String: Date]
}

/// The daily reminders (Android: notifications/DailyNotificationManager.kt, same names, times and
/// defaults). iOS schedules them on the phone: the next seven days are planned each time the app
/// opens, so the morning reminder carries that day's real headline once the app has it (Today
/// fetches tomorrow's reading ahead), and the night one carries that day's journal question.
@MainActor enum DailyReminders {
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
    static var client: any DailyReminderClient = SystemDailyReminderClient()
    static var defaults: UserDefaults = .standard
    private static var generation = UUID()
    private static var adding = Set<String>()

    static func isOn(_ slot: Slot) -> Bool {
        defaults.object(forKey: prefix + slot.id) as? Bool ?? slot.defaultOn
    }

    static func set(_ slot: Slot, on: Bool) {
        defaults.set(on, forKey: prefix + slot.id)
    }

    /// Replaces every planned reminder with the next seven days of the slots that are on. Does
    /// nothing until the reader has allowed notifications.
    static func reschedule(profile: UserProfile?, now: Date = Date()) async {
        guard let profile, profile == ProfileStore.shared.profile,
              (1 ... 12).contains(profile.birthMonth), (1 ... 31).contains(profile.birthDay) else { return }
        guard let session = DailyLoopRuntime.session else { return }
        let record = DailyLoopRuntime.record
        let owner = session.owner, ticket = UUID(), basis = client.selectionID
        let zone = TimeZone.current
        generation = ticket
        func current() -> Bool {
            !Task.isCancelled && ticket == generation && DailyLoopRuntime.session == session &&
                ProfileStore.shared.profile == profile && client.selectionID == basis &&
                DailyLoopRuntime.record == record && TimeZone.current == zone
        }
        let allowed = await client.authorized()
        guard current() else { return }
        let ledger = DailyLoopRuntime.deliveryLedger
        let awaiting = ledger.awaitingCancellation()
        let pending = await client.pendingIdentifiers().filter(isDaily)
        guard current() else { return }
        ledger.confirmCancellations(awaiting, pending: Set(pending))
        if !pending.isEmpty {
            ledger.cancel(Set(pending), except: adding)
            client.remove(pending)
        }
        if record?.settings.mode != .reminders {
            guard allowed, let record, record.settings.mode == .contextual else { return }
            if !pending.isEmpty {
                let awaiting = ledger.awaitingCancellation()
                let afterRemoval = await client.pendingIdentifiers()
                guard current() else { return }
                ledger.confirmCancellations(awaiting, pending: Set(afterRemoval))
            }
            guard let reserved = ledger.reservations() else { return }
            let requests = await DailyLoopRuntime.requests(expected: record, now: now, ticket: ticket, reserved: reserved)
            guard current() else { return }
            for item in requests {
                guard ledger.reserve(id: item.request.identifier, fire: item.fire, limit: item.limit, observed: item.observed) else { continue }
                await add(item.request)
                guard current() else {
                    cancel(item.request.identifier)
                    return
                }
            }
            return
        }
        guard allowed, let sign = await client.readingSign(profile: profile), current() else { return }
        let ownerTag = legacyOwnerTag(owner)
        var calendar = Calendar.current
        calendar.timeZone = zone

        for offset in 0 ..< 7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) else { continue }
            for slot in slots where isOn(slot) {
                guard current() else { return }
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
                let id = "\(prefix)\(slot.id).\(ownerTag).\(ticket.uuidString).\(DailyHoroscopeService.dateKey(day))"
                let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
                // Preserve fixed reminders if their auxiliary budget file is unavailable.
                _ = ledger.reserve(id: id, fire: fire)
                await add(request)
                guard current() else {
                    cancel(id)
                    return
                }
            }
        }
    }
    static func cancelAll() {
        generation = UUID()
        DailyLoopRuntime.deliveryLedger.cancelAll(except: adding)
        client.removeAll()
    }

    private static func add(_ request: UNNotificationRequest) async {
        adding.insert(request.identifier)
        await client.add(request)
        adding.remove(request.identifier)
    }

    private static func cancel(_ id: String) {
        DailyLoopRuntime.deliveryLedger.cancel([id], except: adding)
        client.remove([id])
    }

    static func isDaily(_ id: String) -> Bool {
        id.hasPrefix(prefix) || id.hasPrefix(DailyLoopReceipt.prefix)
    }

    static func matchesLegacyOwner(_ id: String, owner: String) -> Bool {
        slots.contains { id.hasPrefix(prefix + $0.id + "." + legacyOwnerTag(owner) + ".") }
    }

    private static func legacyOwnerTag(_ owner: String) -> String {
        SHA256.hash(data: Data(owner.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

}

@MainActor protocol DailyReminderClient {
    var selectionID: String { get }
    func readingSign(profile: UserProfile) async -> String?
    func authorized() async -> Bool
    func pendingIdentifiers() async -> [String]
    func remove(_ identifiers: [String])
    func removeAll()
    func add(_ request: UNNotificationRequest) async
}

@MainActor private struct SystemDailyReminderClient: DailyReminderClient {
    var selectionID: String { DailyReadingSelectionStore.shared.saved ?? "SUN" }
    func readingSign(profile: UserProfile) async -> String? { await DailyReadingChoiceBridge.sign(profile: profile) }
    func authorized() async -> Bool {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        return status == .authorized || status == .provisional
    }
    func pendingIdentifiers() async -> [String] { await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier) }
    func remove(_ identifiers: [String]) { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers) }
    func removeAll() { UNUserNotificationCenter.current().removeAllPendingNotificationRequests() }
    func add(_ request: UNNotificationRequest) async { try? await UNUserNotificationCenter.current().add(request) }
}
