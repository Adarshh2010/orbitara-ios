import CryptoKit
import FirebaseAuth
import UIKit
import UserNotifications

@MainActor enum DailyLoopRuntime {
    private static let directory = URL.applicationSupportDirectory.appending(path: "DailyLoop", directoryHint: .isDirectory)
    static let deliveryLedger = DailyLoopDeliveryLedger(
        storage: DailyLoopSignalStorage(directory: directory.appending(path: "DeliveryBudget", directoryHint: .isDirectory)),
        available: { UIApplication.shared.isProtectedDataAvailable }
    )
    private static let preferenceFiles = DailyLoopSignalStorage(directory: directory.appending(path: "Settings", directoryHint: .isDirectory))
    static let settings = DailyLoopSettingsStore(
        storage: preferenceFiles,
        current: { session }, available: { UIApplication.shared.isProtectedDataAvailable },
        eraseHistory: eraseSignals
    )
    private static let signals = DailyLoopSignalsStore(
        storage: DailyLoopSignalStorage(directory: directory.appending(path: "History", directoryHint: .isDirectory)),
        current: currentHistoryLease, available: { UIApplication.shared.isProtectedDataAvailable }
    )

    private static func eraseSignals(_ owner: String) -> Bool { signals.clear(owner: owner) }

    private static func currentHistoryLease() -> DailyLoopSignalLease? {
        guard let session, UserDefaults.standard.integer(forKey: cleanupKey(session.owner)) == 0 else { return nil }
        return settings.historyLease(expected: session)
    }

    static var session: ProfileSessionLease? {
        let auth = AuthService.shared
        let profiles = ProfileStore.shared
        let sdk = Auth.auth().currentUser.map { ProfileIdentity(key: $0.uid, isGuest: $0.isAnonymous) } ?? .local
        guard auth.profileIdentity == sdk, profiles.profile != nil, profiles.recoveryPhase == .none,
              profiles.authenticationKind == nil, !auth.showsBlockedCredential, auth.deletingAccount == nil,
              !AdminPreviewStore.shared.isActive else { return nil }
        return profiles.lease
    }

    static var record: DailyLoopSettingsStore.Record? {
        guard let session, retryCleanup(owner: session.owner) else { return nil }
        return settings.snapshot(expected: session)
    }

    static func history(for lease: ProfileSessionLease) -> DailyLoopSignalRecord? {
        guard retryCleanup(owner: lease.owner), let consent = settings.historyLease(expected: lease) else { return nil }
        return signals.snapshot(expected: consent)
    }

    static func forget(owner: String, deleteSettings: Bool = false) {
        let key = cleanupKey(owner)
        UserDefaults.standard.set(max(UserDefaults.standard.integer(forKey: key), deleteSettings ? 2 : 1), forKey: key)
        _ = retryCleanup(owner: owner)
    }

    private static func retryCleanup(owner: String) -> Bool {
        let key = cleanupKey(owner)
        let operation = UserDefaults.standard.integer(forKey: key)
        guard operation != 0 else { return true }
        guard UIApplication.shared.isProtectedDataAvailable, signals.clear(owner: owner) else { return false }
        if operation == 2 {
            do { try preferenceFiles.remove(owner: owner) }
            catch { return false }
        }
        UserDefaults.standard.removeObject(forKey: key)
        return true
    }

    private static func cleanupKey(_ owner: String) -> String {
        "orbitara.dailyLoop.cleanup." + DailyLoopReceipt.tag(owner)
    }

    static func refreshAfterSettingsChange(profile: UserProfile, expected: ProfileSessionLease) async {
        guard session == expected else { return }
        let saved = record
        let center = UNUserNotificationCenter.current()
        let delivered = await center.deliveredNotifications()
        guard !Task.isCancelled, session == expected, record == saved else { return }
        if saved?.settings.usesHistory == true { observeCampaigns(delivered) }
        let ids = delivered.filter { !($0.request.trigger is UNPushNotificationTrigger) }
            .map { $0.request.identifier }.filter(DailyReminders.isDaily)
        center.removeDeliveredNotifications(withIdentifiers: ids)
        await DailyReminders.reschedule(profile: profile)
    }

    static func activate() async {
        guard let session, let record else {
            await DailyReminders.reschedule(profile: ProfileStore.shared.profile)
            return
        }
        if record.resetRequired { settings.retryReset(expected: session) }
        guard record.settings.usesHistory else {
            await DailyReminders.reschedule(profile: ProfileStore.shared.profile)
            return
        }
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        guard !Task.isCancelled, self.session == session else { return }
        if status == .authorized || status == .provisional,
           let consent = settings.historyLease(expected: session) {
            let delivered = await center.deliveredNotifications()
            guard !Task.isCancelled, self.session == session else { return }
            if currentHistoryLease() == consent { observeCampaigns(delivered) }
            for notification in delivered where !(notification.request.trigger is UNPushNotificationTrigger) {
                let request = notification.request
                if let receipt = DailyLoopReceipt.decode(request.content.userInfo, id: request.identifier),
                   receipt.matches(consent), receipt.contains(delivery: notification.date) {
                    signals.recordSent(id: request.identifier, beat: receipt.beat, deliveredAt: notification.date, expected: consent)
                }
            }
            signals.recordOpen(expected: consent)
        }
        await DailyReminders.reschedule(profile: ProfileStore.shared.profile)
    }

    static func observeCampaign(_ attribution: NotificationAttribution, deliveredAt: Date) {
        guard attribution.slot == .campaign, let session, record?.settings.usesHistory == true,
              deliveryLedger.observe(["campaign." + attribution.identity: deliveredAt]) else { return }
        Task {
            guard self.session == session else { return }
            await DailyReminders.reschedule(profile: ProfileStore.shared.profile)
        }
    }

    private static func observeCampaigns(_ delivered: [UNNotification]) {
        var observations: [String: Date] = [:]
        for notification in delivered where notification.request.trigger is UNPushNotificationTrigger {
            let request = notification.request
            if let attribution = NotificationAttribution(userInfo: request.content.userInfo,
                requestIdentifier: request.identifier, remote: true), attribution.slot == .campaign {
                observations["campaign." + attribution.identity] = notification.date
            }
        }
        deliveryLedger.observe(observations)
    }

    static func questionConsent(expected: ProfileSessionLease) -> UUID? {
        guard session == expected, retryCleanup(owner: expected.owner) else { return nil }
        return settings.historyLease(expected: expected, question: true)?.consent
    }

    static func recordQuestion(_ text: String, category: String, followUp: String?, expected: ProfileSessionLease,
                               revision: UUID?) async {
        guard let revision, questionConsent(expected: expected) == revision else { return }
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        guard !Task.isCancelled, status == .authorized || status == .provisional,
              questionConsent(expected: expected) == revision,
              let consent = settings.historyLease(expected: expected, question: true) else { return }
        if signals.recordQuestion(text, category: category, expected: consent) {
            signals.setFollowUp(followUp, expected: consent)
        }
    }

    static func requests(expected record: DailyLoopSettingsStore.Record, now: Date, ticket: UUID,
                         reserved: [String: Date]) async -> [DailyLoopQueuedRequest] {
        guard let session, !record.resetRequired else { return [] }
        let settings = record.settings
        let provider = DailyLoopFactsProvider.live()
        let zone = TimeZone.current
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        var utc = calendar
        utc.timeZone = .gmt
        let history = history(for: session)
        var result: [DailyLoopQueuedRequest] = []
        let observed = Dictionary(uniqueKeysWithValues: (history?.receipts ?? []).map {
            (DailyLoopDeliveryLedger.fingerprint($0.id), $0.at)
        })
        var occupied = reserved.merging(observed) { _, delivery in delivery }
        for offset in 0..<7 {
            guard self.session == session, self.record == record, !Task.isCancelled else { return [] }
            guard let date = calendar.date(byAdding: .day, value: offset, to: now),
                  let snapshot = await provider.prepare(dayContaining: date, now: now, privacy: settings.privacy),
                  var context = snapshot.context(frequency: settings.frequency, preferredMorning: settings.morning,
                    preferredEvening: settings.evening, typicalMorningHour: history?.typicalHour(in: 6...11),
                    typicalEveningHour: history?.typicalHour(in: 15...21)),
                  self.session == session, self.record == record, TimeZone.current == zone else { continue }
            context.eligible = context.eligible.filter { settings.categories.contains(.init(beat: $0)) }
            if !settings.categories.contains(.streak) { context.streak = 0 }
            context.morningFollowsRoutine = settings.usesUsualMorning
            context.eveningFollowsRoutine = settings.usesUsualEvening
            let sent = history?.receipts.filter { calendar.isDate($0.at, inSameDayAs: date) } ?? []
            let cap = DailyLoopPolicy.budget(frequency: context.frequency, daysAway: context.daysAway, dayOfYear: context.day.dayOfYear)
            let limit = DailyLoopDeliveryLimit(calendar: calendar, cap: cap)
            for item in DailyLoopPolicy.plan(context) {
                guard !sent.contains(where: { $0.beat == item.beat }),
                      settings.allows(item.beat, minute: item.minuteOfDay),
                      let fire = calendar.date(bySettingHour: item.minuteOfDay / 60, minute: item.minuteOfDay % 60,
                          second: 0, of: date, matchingPolicy: .strict),
                      snapshot.interval.contains(fire), fire > max(now, Date()),
                      item.beat == .glance || fire.timeIntervalSince(now) >= 3600,
                      limit.allows(fire, occupied: occupied.values) else { continue }
                let candidates = snapshot.candidates(for: item.beat, at: fire)
                guard !candidates.isEmpty else { continue }
                let candidate = candidates[(context.day.dayOfYear + item.minuteOfDay) % candidates.count]
                let receipt = DailyLoopReceipt(ownerTag: DailyLoopReceipt.tag(session.owner), revision: record.revision,
                    beat: item.beat, fire: fire, expires: snapshot.interval.end, destination: candidate.destination)
                guard let data = try? JSONEncoder().encode(receipt) else { continue }
                let content = UNMutableNotificationContent()
                content.title = candidate.line.title
                content.body = candidate.line.body
                content.sound = settings.silent ? nil : .default
                content.threadIdentifier = "orbitara.contextual"
                content.userInfo = [DailyLoopReceipt.key: data]
                let id = "\(DailyLoopReceipt.prefix)\(ticket.uuidString).\(offset).\(item.beat.rawValue)"
                let trigger = UNCalendarNotificationTrigger(dateMatching:
                    utc.dateComponents([.calendar, .timeZone, .year, .month, .day, .hour, .minute], from: fire), repeats: false)
                let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
                result.append(DailyLoopQueuedRequest(request: request, fire: fire, limit: limit, observed: observed))
                occupied[id] = fire
            }
        }
        return result
    }

    static func open(_ receipt: DailyLoopReceipt, id: String, deliveredAt: Date) {
        guard let session, retryCleanup(owner: session.owner),
              let consent = settings.historyLease(expected: session), receipt.matches(consent),
              receipt.contains(delivery: deliveredAt), receipt.contains(delivery: Date()) else { return }
        signals.recordSent(id: id, beat: receipt.beat, deliveredAt: deliveredAt, expected: consent)
        signals.recordOpened(id: id, expected: consent)
        AppRouter.shared.openDailyLoop(receipt.destination)
    }
}

nonisolated struct DailyLoopReceipt: Codable, Sendable {
    static let prefix = "orbitara.contextual."
    static let key = "dailyLoop"
    let ownerTag: String
    let revision: UUID
    let beat: DailyLoopPolicy.Beat
    let fire: Date
    let expires: Date
    let destination: DailyLoopContent.Destination

    static func decode(_ info: [AnyHashable: Any], id: String) -> Self? {
        guard id.hasPrefix(prefix), let data = info[key] as? Data, data.count <= 4096,
              let value = try? JSONDecoder().decode(Self.self, from: data),
              value.expires > value.fire, value.expires.timeIntervalSince(value.fire) <= 90_000 else { return nil }
        return value
    }

    func matches(_ consent: DailyLoopSignalLease) -> Bool {
        ownerTag == Self.tag(consent.owner) && revision == consent.consent
    }

    func contains(delivery: Date) -> Bool { delivery >= fire && delivery < expires }

    static func tag(_ owner: String) -> String {
        SHA256.hash(data: Data(("Orbitara DailyLoop|" + owner).utf8)).prefix(16)
            .map { String(format: "%02x", $0) }.joined()
    }
}
