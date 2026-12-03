import Foundation

nonisolated struct DailyLoopSettings: Codable, Equatable, Sendable {
    /// An account without saved settings stays on its existing reminder switches.
    enum Mode: String, Codable, Sendable { case reminders, contextual, off }
    enum Category: String, Codable, CaseIterable, Sendable {
        case readings, relationships, tarot, sky, ask, journal, streak, discoveries

        init(beat: DailyLoopPolicy.Beat) {
            switch beat {
            case .glance, .weekAhead, .lucky, .winBack: self = .readings
            case .person, .match: self = .relationships
            case .card: self = .tarot
            case .sky, .tense: self = .sky
            case .askHook, .askThread: self = .ask
            case .journal: self = .journal
            case .streak: self = .streak
            case .practice, .selfNote, .read, .notice: self = .discoveries
            }
        }
    }
    struct QuietHours: Codable, Equatable, Sendable {
        var enabled = true
        var start = 22 * 60 + 30
        var end = 6 * 60 + 45

        var isValid: Bool { (0..<1440).contains(start) && (0..<1440).contains(end) }

        func blocks(minute: Int) -> Bool {
            guard (0..<1440).contains(minute), isValid else { return true }
            guard enabled else { return false }
            // Equal endpoints mean quiet all day, matching the Android gate.
            return start < end ? minute >= start && minute < end : minute >= start || minute < end
        }
    }

    var mode: Mode = .reminders
    var frequency: DailyLoopPolicy.Frequency = .personalizedOnly
    var privacy: DailyLoopContent.Privacy = .discreet
    var quietHours = QuietHours()
    var morning = 8 * 60
    var evening = 18 * 60
    var morningFollowsRoutine: Bool?
    var eveningFollowsRoutine: Bool?
    var silent = false
    var categories = Set(Category.allCases)

    var isValid: Bool {
        // The separate mode retains the selected frequency when notifications are off.
        frequency != .off && quietHours.isValid && (0..<1440).contains(morning) && (0..<1440).contains(evening)
    }
    var usesHistory: Bool { isValid && mode == .contextual }
    var usesQuestionHistory: Bool { usesHistory && categories.contains(.ask) }
    var usesUsualMorning: Bool { morningFollowsRoutine ?? (morning == 8 * 60) }
    var usesUsualEvening: Bool { eveningFollowsRoutine ?? (evening == 18 * 60) }

    func summary(authorized: Bool, fixedReminders: Int) -> String {
        if mode == .off || (mode == .reminders && fixedReminders == 0) ||
            (mode == .contextual && categories.isEmpty) { return "Off" }
        if !authorized { return "Off in Settings" }
        switch mode {
        case .reminders: return fixedReminders == 1 ? "1 fixed reminder" : "\(fixedReminders) fixed reminders"
        case .contextual:
            if quietHours.enabled && quietHours.start == quietHours.end { return "Quiet all day" }
            return "Up to \(frequency.cap) daily"
        case .off: return "Off"
        }
    }

    func allows(_ beat: DailyLoopPolicy.Beat, minute: Int) -> Bool {
        usesHistory && categories.contains(Category(beat: beat)) && !quietHours.blocks(minute: minute)
    }
}

/// Persists consent before erasure. An interrupted or failed reset survives a relaunch;
/// neither the previous consent lease nor an unreadable preference can reenable history.
@MainActor final class DailyLoopSettingsStore {
    nonisolated struct Record: Codable, Equatable, Sendable {
        let schema: Int
        let owner: String
        let revision: UUID
        let settings: DailyLoopSettings
        let resetRequired: Bool

        init(owner: String, settings: DailyLoopSettings = .init(), resetRequired: Bool = false, revision: UUID = UUID()) {
            schema = 1; self.owner = owner; self.revision = revision
            self.settings = settings; self.resetRequired = resetRequired
        }
    }
    enum Result: Equatable { case saved, cleanupPending, unavailable }

    private let storage: any DailyLoopOwnedPersistence
    private let current: () -> ProfileSessionLease?
    private let available: () -> Bool
    private let eraseHistory: (String) -> Bool
    private var busy = false
    private static let unsavedRevision = UUID(uuid: (0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0))

    init(storage: any DailyLoopOwnedPersistence, current: @escaping () -> ProfileSessionLease?,
         available: @escaping () -> Bool, eraseHistory: @escaping (String) -> Bool) {
        self.storage = storage; self.current = current; self.available = available; self.eraseHistory = eraseHistory
    }

    /// Missing settings leave the account on its legacy choices without writing any file.
    /// Nil means inaccessible or unknown; callers must not interpret it as legacy defaults.
    func snapshot(expected lease: ProfileSessionLease) -> Record? {
        guard !busy else { return nil }
        return load(lease)
    }

    func historyLease(expected lease: ProfileSessionLease, question: Bool = false) -> DailyLoopSignalLease? {
        guard let record = snapshot(expected: lease), !record.resetRequired, record.settings.usesHistory,
              !question || record.settings.usesQuestionHistory else { return nil }
        return DailyLoopSignalLease(session: lease, consent: record.revision,
                                    allowsQuestions: record.settings.usesQuestionHistory)
    }

    @discardableResult func update(_ settings: DailyLoopSettings, expected lease: ProfileSessionLease) -> Result {
        change(expected: lease, settings: settings, forceReset: false)
    }

    /// Call on an owned session before relinquishing it. A later session may retry a pending
    /// reset for that owner, but never reads history until the removal completes.
    @discardableResult func resetHistory(expected lease: ProfileSessionLease) -> Result {
        change(expected: lease, settings: nil, forceReset: true)
    }

    @discardableResult func retryReset(expected lease: ProfileSessionLease) -> Result {
        change(expected: lease, settings: nil, forceReset: false)
    }

    private func change(expected lease: ProfileSessionLease, settings replacement: DailyLoopSettings?,
                        forceReset: Bool) -> Result {
        guard !busy else { return .unavailable }
        busy = true
        defer { busy = false }
        guard let previous = load(lease) else { return .unavailable }
        let settings = replacement ?? previous.settings
        guard settings.isValid else { return .unavailable }
        let mustReset = previous.resetRequired || forceReset ||
            (previous.settings.usesHistory && !settings.usesHistory) ||
            (previous.settings.usesQuestionHistory && !settings.usesQuestionHistory)
        if !mustReset, previous.settings == settings { return .saved }

        // Save the new consent/disabled state and the reset marker together before cleanup.
        // If disk access fails or the owner changed, don't attempt to remove another session's data.
        let next = Record(owner: lease.owner, settings: settings, resetRequired: mustReset)
        guard save(next, expected: lease) else { return .unavailable }
        guard mustReset else { return .saved }
        guard eraseHistory(lease.owner) else { return .cleanupPending }
        return save(Record(owner: lease.owner, settings: settings), expected: lease) ? .saved : .cleanupPending
    }

    private func authorized(_ lease: ProfileSessionLease) -> Bool {
        current() == lease && available() && !lease.owner.isEmpty && lease.owner.utf8.count <= 256
    }

    private func load(_ lease: ProfileSessionLease) -> Record? {
        guard authorized(lease) else { return nil }
        do {
            guard let data = try storage.read(owner: lease.owner) else {
                return authorized(lease) ? Record(owner: lease.owner, revision: Self.unsavedRevision) : nil
            }
            guard data.count <= 8192, Self.knownKeys(data),
                  let record = try? JSONDecoder().decode(Record.self, from: data),
                  record.schema == 1, record.owner == lease.owner, record.revision != Self.unsavedRevision, record.settings.isValid,
                  authorized(lease) else { return nil }
            return record
        } catch { return nil }
    }

    private func save(_ record: Record, expected lease: ProfileSessionLease) -> Bool {
        guard authorized(lease), let data = try? JSONEncoder().encode(record), data.count <= 8192 else { return false }
        do {
            try storage.write(data, owner: lease.owner)
            return authorized(lease)
        } catch { return false }
    }

    private static func knownKeys(_ data: Data) -> Bool {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              Set(root.keys) == ["schema", "owner", "revision", "settings", "resetRequired"],
              let settings = root["settings"] as? [String: Any],
              Set(settings.keys) == ["mode", "frequency", "privacy", "quietHours", "morning", "evening", "silent", "categories"],
              let quiet = settings["quietHours"] as? [String: Any],
              Set(quiet.keys) == ["enabled", "start", "end"] else { return false }
        return true
    }
}
