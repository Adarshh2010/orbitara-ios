import Foundation

@MainActor private final class OwnedFiles: DailyLoopOwnedPersistence {
    var data: [String: Data] = [:]
    var writes = 0, reads = 0, removes = 0
    var failWriteAt: Int?, failRemove = false
    var didWrite: (() -> Void)?

    func read(owner: String) throws -> Data? { reads += 1; return data[owner] }
    func write(_ value: Data, owner: String) throws {
        writes += 1
        if writes == failWriteAt { throw CocoaError(.fileWriteNoPermission) }
        data[owner] = value
        let action = didWrite; didWrite = nil; action?()
    }
    func remove(owner: String) throws {
        removes += 1
        if failRemove { throw CocoaError(.fileWriteNoPermission) }
        data.removeValue(forKey: owner)
    }
}

@MainActor private final class SettingsFixture {
    let a = ProfileSessionLease(owner: "settings-fixture-A", epoch: UUID())
    let b = ProfileSessionLease(owner: "settings-fixture-B", epoch: UUID())
    let prefs = OwnedFiles(), history = OwnedFiles()
    var session: ProfileSessionLease?, unlocked = true
    var settings: DailyLoopSettingsStore!, signals: DailyLoopSignalsStore!
    var beforeErase: (() -> Void)?

    init() { session = a; restart() }

    func restart() {
        settings = .init(storage: prefs, current: { [unowned self] in session }, available: { [unowned self] in unlocked },
                         eraseHistory: { [unowned self] owner in beforeErase?(); return signals.clear(owner: owner) })
        signals = .init(storage: history, current: { [unowned self] in
            session.flatMap { settings.historyLease(expected: $0) }
        }, available: { [unowned self] in unlocked })
    }
}

@main enum DailyLoopSettingsChecks {
    @MainActor static func main() throws {
        let h = SettingsFixture(), a = h.a, b = h.b
        let fallback = h.settings.snapshot(expected: a)!
        precondition(fallback.settings.mode == .reminders && h.settings.historyLease(expected: a) == nil)
        precondition(fallback == h.settings.snapshot(expected: a) && h.prefs.writes == 0 && h.history.reads == 0)
        precondition(h.settings.update(fallback.settings, expected: a) == .saved && h.prefs.writes == 0)

        var on = fallback.settings
        on.mode = .contextual
        precondition(on.frequency.cap == 2 && on.privacy == .discreet)
        precondition(on.usesUsualMorning && on.usesUsualEvening)
        precondition(on.summary(authorized: true, fixedReminders: 0) == "Up to 2 daily")
        precondition(on.summary(authorized: false, fixedReminders: 0) == "Off in Settings")
        precondition(fallback.settings.summary(authorized: true, fixedReminders: 1) == "1 fixed reminder")
        precondition(fallback.settings.summary(authorized: true, fixedReminders: 0) == "Off")
        var chosen = on
        chosen.morningFollowsRoutine = false
        chosen.eveningFollowsRoutine = false
        let roundTrip = try JSONDecoder().decode(DailyLoopSettings.self, from: JSONEncoder().encode(chosen))
        precondition(!roundTrip.usesUsualMorning && !roundTrip.usesUsualEvening)
        chosen.quietHours.start = chosen.quietHours.end
        precondition(chosen.summary(authorized: true, fixedReminders: 0) == "Quiet all day")
        precondition(h.settings.update(on, expected: a) == .saved)
        let original = h.settings.historyLease(expected: a, question: true)!
        precondition(h.signals.recordQuestion("Temporary private history", category: "Growth", expected: original))
        var quieter = on; quieter.silent = true
        precondition(h.settings.update(quieter, expected: a) == .saved)
        precondition(!h.signals.recordOpen(expected: original), "Old callbacks retained consent after a preference change")
        let newer = h.settings.historyLease(expected: a)!
        precondition(h.signals.snapshot(expected: newer)?.questions.count == 1)

        var noAsk = quieter; noAsk.categories.remove(.ask)
        h.history.failRemove = true
        h.beforeErase = {
            let marker = try! JSONDecoder().decode(DailyLoopSettingsStore.Record.self, from: h.prefs.data[a.owner]!)
            precondition(marker.resetRequired && !marker.settings.categories.contains(.ask))
            precondition(h.settings.historyLease(expected: a) == nil)
        }
        precondition(h.settings.update(noAsk, expected: a) == .cleanupPending)
        precondition(h.history.data[a.owner] != nil && h.settings.historyLease(expected: a) == nil)
        h.restart()
        precondition(h.settings.snapshot(expected: a)?.resetRequired == true)
        precondition(h.settings.historyLease(expected: a) == nil, "Relaunch reopened history after failed erasure")
        precondition(!h.signals.recordOpen(expected: newer))
        h.history.failRemove = false
        precondition(h.settings.retryReset(expected: a) == .saved && h.history.data[a.owner] == nil)
        h.beforeErase = nil
        precondition(h.settings.historyLease(expected: a, question: true) == nil)
        let noAskLease = h.settings.historyLease(expected: a)!
        precondition(h.signals.snapshot(expected: noAskLease)?.questions.isEmpty == true)
        precondition(!h.signals.recordQuestion("This cannot enter the history", category: "Growth", expected: noAskLease))
        precondition(!h.signals.setFollowUp("This cannot enter the history", expected: noAskLease))
        precondition(h.signals.recordOpen(expected: noAskLease), "Disabling Ask should not disable open-hour learning")

        // Failure to commit the reset barrier must leave the earlier record untouched.
        let previous = h.prefs.data[a.owner], removes = h.history.removes
        h.prefs.failWriteAt = h.prefs.writes + 1
        var off = noAsk; off.mode = .off
        precondition(h.settings.update(off, expected: a) == .unavailable)
        precondition(h.prefs.data[a.owner] == previous && h.history.removes == removes)
        // Failure to release an already-written barrier is safe, even when erasure succeeded.
        h.prefs.failWriteAt = h.prefs.writes + 2
        precondition(h.settings.update(off, expected: a) == .cleanupPending)
        h.restart()
        precondition(h.settings.snapshot(expected: a)?.settings.mode == .off && h.settings.historyLease(expected: a) == nil)
        h.prefs.failWriteAt = nil
        precondition(h.settings.retryReset(expected: a) == .saved)
        precondition(h.settings.snapshot(expected: a)?.resetRequired == false)

        h.session = b
        precondition(h.settings.snapshot(expected: a) == nil && h.settings.update(on, expected: a) == .unavailable)
        precondition(h.settings.snapshot(expected: b)?.settings.mode == .reminders)
        let reads = h.prefs.reads
        h.unlocked = false
        precondition(h.settings.snapshot(expected: b) == nil && h.prefs.reads == reads)
        h.unlocked = true
        h.prefs.didWrite = { h.session = a }
        precondition(h.settings.update(on, expected: b) == .unavailable)
        precondition(h.settings.snapshot(expected: a)?.settings.mode == .off)

        let valid = h.prefs.data[a.owner]!
        for change in ["schema", "owner", "unknown", "malformed"] {
            var json = try JSONSerialization.jsonObject(with: valid) as! [String: Any]
            switch change {
            case "schema": json["schema"] = 2
            case "owner": json["owner"] = b.owner
            case "unknown": json["unknown"] = "future value"
            default:
                var settings = json["settings"] as! [String: Any]
                settings["morning"] = -1; json["settings"] = settings
            }
            let bad = try JSONSerialization.data(withJSONObject: json)
            h.prefs.data[a.owner] = bad
            precondition(h.settings.snapshot(expected: a) == nil && h.settings.update(on, expected: a) == .unavailable)
            precondition(h.prefs.data[a.owner] == bad)
        }

        precondition(on.allows(.glance, minute: 405) && !on.allows(.glance, minute: 404))
        precondition(on.allows(.journal, minute: 1349) && !on.allows(.journal, minute: 1350))
        precondition(!noAsk.allows(.askHook, minute: 900) && !noAsk.allows(.askThread, minute: 900))
        precondition(noAsk.allows(.card, minute: 900) && !off.allows(.card, minute: 900))
        var quiet = DailyLoopSettings.QuietHours(enabled: true, start: 600, end: 660)
        precondition(!quiet.blocks(minute: 599) && quiet.blocks(minute: 600) && !quiet.blocks(minute: 660))
        quiet.end = quiet.start
        precondition((0..<1440).allSatisfy { quiet.blocks(minute: $0) })
        quiet.enabled = false
        precondition(!quiet.blocks(minute: 600) && quiet.blocks(minute: 1440))
        print("DailyLoop settings passed: migration, explicit opt-in, account/lease gates, durable reset and restart recovery, invalid record preservation, categories and quiet hours.")
    }
}
