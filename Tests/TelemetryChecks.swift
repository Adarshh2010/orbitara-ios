import Foundation

@MainActor private final class ReportingHarness {
    var uid = "reader-A", signedIn = false, date = Date(timeIntervalSince1970: 1793000000), day = "2026-10-26"
    var events: [ProductEvent] = [], identities: [String?] = [], modes: [(Bool, Bool)] = [], errors: [(TelemetryOperation, TelemetryFailure)] = []
    var requests: [(String, TelemetryBatch)] = [], status: Int? = 200, hold = false
    var completedRequests = 0
    var waiting: CheckedContinuation<Int?, Never>?
    var adapter: TelemetryStore.Adapter {
        TelemetryStore.Adapter(collection: { self.modes.append(($0, $1)) }, identify: { self.identities.append($0) },
            event: { self.events.append($0) }, error: { self.errors.append(($0, $1)) })
    }
    func send(_ uid: String, _ batch: TelemetryBatch) async -> Int? {
        defer { completedRequests += 1 }
        requests.append((uid, batch))
        if hold { return await withCheckedContinuation { waiting = $0 } }
        return status
    }
    func resume(_ code: Int?) { let continuation = waiting; waiting = nil; hold = false; continuation?.resume(returning: code) }
}

@main enum TelemetryChecks {
    static func expect(_ condition: Bool, _ reason: String) { precondition(condition, reason) }
    @MainActor private static func make(_ harness: ReportingHarness, _ defaults: UserDefaults, _ storage: TelemetryStorage, enabled: Bool = false) -> TelemetryStore {
        TelemetryStore(defaults: defaults, storage: storage, defaultEnabled: enabled, account: { harness.uid }, signedIn: { harness.signedIn },
            now: { harness.date }, day: { harness.day }, context: { ["platform": .text("ios"), "appVersion": .text("1.0"), "appVersionCode": .integer(1), "source": .text("unknown")] },
            adapter: harness.adapter, send: harness.send)
    }
    @MainActor private static func wait(_ condition: () -> Bool) async throws {
        for _ in 0..<1000 { if condition() { return }; try await Task.sleep(for: .milliseconds(2)) }
        preconditionFailure("Reporting task did not settle")
    }
    @MainActor static func main() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let storage = TelemetryStorage(directory: root), suite = "orbitara.telemetry.check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!, harness = ReportingHarness()
        defer { storage.clearAll(); defaults.removePersistentDomain(forName: suite) }
        let store = make(harness, defaults, storage)
        store.record(.feature(.tarot)); store.screen(.home); store.report(.backend, .server)
        expect(harness.events.isEmpty && harness.errors.isEmpty && !store.usageEnabled && !store.diagnosticsEnabled, "Disabled reporting collected events")
        store.setUsage(true); store.firstOpen(freshInstall: true); store.firstOpen(freshInstall: true)
        store.active(true); store.active(true); store.screen(.home); store.screen(.home)
        store.record(.feature(.dailyCard)); store.record(.feature(.dailyCard)); store.record(.answer(milliseconds: 100))
        let saved = storage.read(harness.uid)!
        expect(saved.events.filter { $0.event.name == .firstOpen }.count == 1, "Duplicate first open")
        expect(saved.events.filter { $0.event.name == .sessionStart }.count == 1, "Duplicate foreground session")
        expect(saved.events.filter { $0.event.name == .dailyCard }.count == 1, "Duplicate daily card")
        expect(saved.events.filter { $0.event.name == .firstInsight }.count == 1, "Duplicate first insight")
        expect(harness.events.filter { $0.name == "screen_view" }.count == 1, "Duplicate screen event")
        expect(harness.events.filter { $0.ops?.name == .dailyCard }.count == 1, "Duplicate Firebase daily event")
        store.record(.birthProfile, owner: "reader-B")
        expect(storage.read(harness.uid)!.events == saved.events, "Old UID event was accepted")
        await store.flush(); expect(harness.requests.isEmpty, "Signed-out queue was sent")

        store.setDiagnostics(true); store.report(.backend, .server); store.report(.backend, .server)
        store.report(.purchase, .cancelled); store.report(.journal, .unavailable, owner: "reader-B")
        expect(harness.errors.count == 1, "Errors leaked, cancelled errors reported or rate limit failed")
        harness.date += 61; store.report(.backend, .server)
        expect(harness.errors.count == 2, "Diagnostic rate limit never recovers")
        expect(harness.identities.last! != harness.uid && harness.identities.last!!.count == 64, "Raw UID was used as SDK identifier")

        // Bounded queue, FIFO, retry cap and 60-second rate limit.
        store.setUsage(false); store.setUsage(true)
        for _ in 0..<230 { store.record(.feature(.tarot)); harness.date += 1 }
        expect(storage.read(harness.uid)!.events.count == 200, "Queue is not bounded")
        harness.signedIn = true; harness.status = 500
        await store.flush(); expect(harness.requests.count == 1 && harness.requests[0].1.events.count == 50, "Batch cap/send")
        expect(storage.read(harness.uid)!.events.prefix(50).allSatisfy { $0.attempts == 1 }, "Failure accounting")
        await store.flush(); expect(harness.requests.count == 1, "Rate-limited flush sent another batch")
        harness.date += 60; await store.flush()
        expect(storage.read(harness.uid)!.events.prefix(50).allSatisfy { $0.attempts == 2 }, "Retry accounting")
        harness.date += 60; await store.flush()
        expect(storage.read(harness.uid)!.events.count == 150, "Third failure did not drop only that batch")
        harness.status = 200; harness.date += 60; await store.flush()
        expect(storage.read(harness.uid)!.events.count == 100, "Success did not acknowledge exactly 50")
        let restart = make(harness, defaults, storage)
        expect(restart.usageEnabled && restart.diagnosticsEnabled && storage.read(harness.uid)!.events.count == 100, "Preferences/queue did not survive relaunch")

        harness.hold = true; harness.date += 60
        let overlappingWrite = Task { await store.flush() }
        try await wait { harness.waiting != nil }
        store.record(.journalSaved(created: true)); harness.resume(200); await overlappingWrite.value
        try await wait { storage.read(harness.uid)?.events.count == 51 }
        expect(storage.read(harness.uid)!.events.count == 51 && storage.read(harness.uid)!.events.contains { $0.event.name == .journal }, "Acknowledgement removed events added during upload")

        // A suspended old-account upload cannot acknowledge, retry or recreate a new queue.
        harness.hold = true; harness.date += 60
        let held = Task { await store.flush() }
        try await wait { harness.waiting != nil }
        let beforeConcurrent = harness.requests.count
        await store.flush(); expect(harness.requests.count == beforeConcurrent, "Overlapping flushes")
        store.record(.journalSaved(created: true))
        store.clear(owner: "reader-A")
        harness.uid = "reader-B"; store.reset(); store.record(.authentication(.apple, signup: true))
        let b = storage.read("reader-B")!
        let completedBefore = harness.completedRequests
        harness.resume(200); await held.value
        try await wait { harness.completedRequests > completedBefore }
        expect(storage.read("reader-A") == nil, "Old upload recreated cleared data")
        expect(storage.read("reader-B")!.events == b.events, "Old upload modified the next UID")
        store.record(.feature(.dailyCard))
        expect(storage.read("reader-B")!.events.contains { $0.event.name == .firstInsight }, "New UID inherited another account's first insight")
        store.clear(owner: "reader-A")
        expect(storage.read("reader-B") != nil, "Clearing another account erased current queue")
        harness.hold = true; harness.date += 60
        let optingOut = Task { await store.flush() }
        try await wait { harness.waiting != nil }
        let beforeOptOutCompletion = harness.completedRequests
        store.setUsage(false); let eventCount = harness.events.count
        harness.resume(200); await optingOut.value
        try await wait { harness.completedRequests > beforeOptOutCompletion }
        store.record(.journalSaved(created: true)); await store.flush()
        expect(!FileManager.default.fileExists(atPath: root.path) && harness.events.count == eventCount, "Opt-out retained or sent queued usage")
        store.setDiagnostics(false); let errorCount = harness.errors.count
        store.report(.report, .invalidResponse)
        expect(harness.errors.count == errorCount && harness.identities.last! == nil, "Opt-out retained reporting identity")

        // Storage rejects foreign envelopes, oversize files and unapproved persisted fields.
        var queue = TelemetryQueue(owner: "storage-reader")
        queue.add(OpsEvent(.featureUsed, ["feature": .text("moon"), "email": .text("private@example.invalid"), "reading_kind": .text("private question")]), now: harness.date)
        storage.save(queue)
        expect(storage.read(queue.owner)?.events.first?.event.props == ["feature": .text("moon")], "Private fields survived sanitization")
        let file = root.appendingPathComponent(TelemetryStorage.fingerprint(queue.owner) + ".json")
        var envelope = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
        envelope["owner"] = "different-reader"; try JSONSerialization.data(withJSONObject: envelope).write(to: file)
        expect(storage.read(queue.owner) == nil, "Foreign queue envelope accepted")
        try Data(repeating: 0, count: 256_001).write(to: file)
        expect(storage.read(queue.owner) == nil, "Oversize queue accepted")

        let localRoot = root.appendingPathComponent("local-check"), localStorage = TelemetryStorage(directory: localRoot)
        let local = ReportingHarness(); local.uid = "local"
        let localStore = make(local, defaults, localStorage)
        localStore.setUsage(true); localStore.record(.birthProfile)
        local.uid = "anonymous-reader"; localStore.reset()
        expect(localStorage.read(local.uid)?.events.first?.event.name == .birthProfile && localStorage.read("local") == nil, "First session did not bind its own pre-auth events")
        localStore.clear(owner: local.uid); local.uid = "local"; localStore.reset(); localStore.record(.feature(.tarot))
        local.uid = "next-reader"; localStore.reset()
        expect(localStorage.read(local.uid)?.events.isEmpty == true, "Post-logout local events were attributed to the next account")

        let legacySuite = suite + ".legacy", legacyDefaults = UserDefaults(suiteName: legacySuite)!
        defer { legacyDefaults.removePersistentDomain(forName: legacySuite) }
        let legacyStorage = TelemetryStorage(directory: root.appendingPathComponent("legacy-check"))
        let legacyStore = make(harness, legacyDefaults, legacyStorage, enabled: true)
        legacyStore.firstOpen(freshInstall: false); legacyStore.firstOpen(freshInstall: true)
        expect(legacyStorage.read(harness.uid)?.events.isEmpty == true, "An update was invented as a new install")

        // Product event factories cannot attach question, journal, name or error message fields.
        let malicious = ProductEvent.question(category: "private question with private@example.invalid", length: Int.max)
        expect(malicious.parameters["category"] == .text("General") && malicious.parameters["question_length"] == .integer(10000), "Unbounded/private category")
        let indian = ProductEvent.checkout(.subscription, product: "orbitara_monthly", amount: 399, currency: "INR")!
        expect(indian.parameters["value"] == .number(399) && indian.parameters["currency"] == .text("INR"), "Regional price was rewritten")
        for (price, currency) in [(Double.nan, "USD"), (-1.0, "USD"), (399.0, "invalid")] {
            let event = ProductEvent.purchased(.credits, product: "orbitara_questions_4_", amount: price, currency: currency)!
            expect(event.parameters["value"] == nil && event.parameters["currency"] == nil, "Incomplete/invalid price pair")
            expect(event.name != "purchase", "Store callback double-booked automatic Firebase revenue")
        }
        expect(ProductEvent.checkout(.credits, product: "private@example.invalid", amount: 1, currency: "USD") == nil, "Private product identifier")
        expect(TelemetryEndpoint(rawValue: "ask?question=private") == nil && TelemetryEndpoint(rawValue: "events") == nil, "Unknown route or telemetry recursively measured")
        expect(ProductEvent.backend(.palm, status: 500, milliseconds: 20).parameters["endpoint"] == .text("palmistry"), "Native API route does not match the reporting endpoint")
        for surface in TelemetrySurface.allCases {
            var visit = PaywallVisit(owner: harness.uid, surface: surface, trigger: .profile, started: harness.date)
            expect(visit.close(owner: "old-reader", converted: false, now: harness.date) == nil, "Cross-account dismissal")
            expect(visit.close(owner: harness.uid, converted: false, now: harness.date) == nil, "Duplicate dismissal")
            var cancelled = PaywallVisit(owner: harness.uid, surface: surface, trigger: .profile, started: harness.date)
            expect(cancelled.close(owner: harness.uid, converted: false, now: harness.date + 13)?.parameters["seconds_on_screen"] == .integer(13), "Dismissal duration")
            var converted = PaywallVisit(owner: harness.uid, surface: surface, trigger: .profile, started: harness.date)
            expect(converted.close(owner: harness.uid, converted: true, now: harness.date) == nil, "Purchase counted as a dismissal")
        }

        var contractQueue = TelemetryQueue(owner: "fictional-fixture")
        var events: [ProductEvent] = [.birthProfile, .authentication(.email, signup: true), .journalSaved(created: true), .restored(succeeded: true, entitlements: 1)]
        events += TelemetryFeature.allCases.map(ProductEvent.feature)
        for kind in TelemetryReading.allCases { events += [.reading(kind, completed: false), .reading(kind, completed: true)] }
        for surface in TelemetrySurface.allCases {
            events += [.paywall(surface, trigger: .profile, entitled: false), .dismissed(surface, trigger: .profile, seconds: 3),
                .checkout(surface, product: "orbitara_monthly", amount: 399, currency: "INR")!,
                .purchased(surface, product: "orbitara_monthly", amount: 399, currency: "INR")!, .purchaseFailed(surface, reason: .cancelled), .purchaseFailed(surface, reason: .store)]
        }
        for event in events { if let ops = event.ops { contractQueue.add(ops, now: harness.date) } }
        let batches = stride(from: 0, to: contractQueue.events.count, by: 50).map { index in
            TelemetryBatch(Array(contractQueue.events[index..<min(index + 50, contractQueue.events.count)]), context: ["platform": .text("ios"), "appVersion": .text("1.0"), "appVersionCode": .integer(1), "source": .text("unknown")])
        }
        try JSONEncoder().encode(batches).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        print("Telemetry checks passed: queue/retry/account/opt-out races, typed privacy fields, price currency pairs and paywall outcomes")
    }
}
