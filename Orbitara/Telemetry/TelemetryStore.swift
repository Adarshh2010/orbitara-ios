import Foundation
import Observation

/// Optional reporting is isolated from purchases, answers, account state and their retries.
@MainActor @Observable final class TelemetryStore {
    struct Adapter {
        var collection: (Bool, Bool) -> Void = { _, _ in }
        var identify: (String?) -> Void = { _ in }
        var event: (ProductEvent) -> Void = { _ in }
        var error: (TelemetryOperation, TelemetryFailure) -> Void = { _, _ in }
        var reset: () -> Void = {}
    }
    private(set) var usageEnabled: Bool
    private(set) var diagnosticsEnabled: Bool
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let storage: TelemetryStorage
    @ObservationIgnored private let account: () -> String
    @ObservationIgnored private let signedIn: () -> Bool
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let day: () -> String
    @ObservationIgnored private let send: (String, TelemetryBatch) async -> Int?
    @ObservationIgnored private let context: () -> [String: TelemetryValue]
    @ObservationIgnored private var adapter: Adapter
    @ObservationIgnored private var queue = TelemetryQueue(owner: "")
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var inFlight: UUID?
    @ObservationIgnored private var lastSend: Date?
    @ObservationIgnored private var lastScreen: TelemetryScreen?
    @ObservationIgnored private var foreground = false
    @ObservationIgnored private var canAdoptLocal = true
    @ObservationIgnored private var diagnosticTimes: [String: Date] = [:]
    @ObservationIgnored private var notificationReceipts = NotificationReceiptLedger()
    private static let usageKey = "orbitara.telemetry.usage"
    private static let crashKey = "orbitara.telemetry.diagnostics"

    init(defaults: UserDefaults, storage: TelemetryStorage, defaultEnabled: Bool, account: @escaping () -> String,
         signedIn: @escaping () -> Bool, now: @escaping () -> Date = Date.init, day: @escaping () -> String,
         context: @escaping () -> [String: TelemetryValue], adapter: Adapter? = nil,
         send: @escaping (String, TelemetryBatch) async -> Int?) {
        self.defaults = defaults; self.storage = storage; self.account = account; self.signedIn = signedIn
        let resolvedAdapter = adapter ?? Adapter()
        self.now = now; self.day = day; self.context = context; self.adapter = resolvedAdapter; self.send = send
        usageEnabled = defaults.object(forKey: Self.usageKey) as? Bool ?? defaultEnabled
        diagnosticsEnabled = defaults.object(forKey: Self.crashKey) as? Bool ?? defaultEnabled
        resolvedAdapter.collection(usageEnabled, diagnosticsEnabled)
        reset()
        if !usageEnabled { storage.clearAll() }
    }
    func setUsage(_ enabled: Bool) {
        guard enabled != usageEnabled else { return }
        usageEnabled = enabled; defaults.set(enabled, forKey: Self.usageKey)
        generation = UUID(); queue = TelemetryQueue(owner: account()); lastScreen = nil
        notificationReceipts = NotificationReceiptLedger()
        storage.clearAll()
        adapter.reset(); adapter.collection(usageEnabled, diagnosticsEnabled)
        adapter.identify(usageEnabled || diagnosticsEnabled ? reportingIdentity : nil)
    }
    func setDiagnostics(_ enabled: Bool) {
        guard enabled != diagnosticsEnabled else { return }
        diagnosticsEnabled = enabled; defaults.set(enabled, forKey: Self.crashKey)
        diagnosticTimes = [:]; adapter.collection(usageEnabled, diagnosticsEnabled)
        adapter.identify(usageEnabled || diagnosticsEnabled ? reportingIdentity : nil)
    }
    private var reportingIdentity: String? { account() == "local" ? nil : TelemetryStorage.fingerprint("Orbitara reporting v1|" + account()) }

    func reset() {
        let uid = account()
        guard uid != queue.owner else { return }
        let anonymous = queue.owner == "local" && canAdoptLocal ? queue.events : []
        if usageEnabled, !queue.owner.isEmpty { storage.save(queue) }
        generation = UUID(); lastScreen = nil; diagnosticTimes = [:]
        notificationReceipts = NotificationReceiptLedger()
        queue = usageEnabled ? storage.read(uid) ?? TelemetryQueue(owner: uid) : TelemetryQueue(owner: uid)
        if uid != "local" {
            canAdoptLocal = false
            queue.events = Array((anonymous + queue.events).suffix(200))
            storage.clear("local")
        }
        adapter.identify(usageEnabled || diagnosticsEnabled ? reportingIdentity : nil)
        if usageEnabled { storage.save(queue) }
    }
    func clear(owner: String) {
        storage.clear(owner); storage.clear("local"); canAdoptLocal = false
        if queue.owner == owner || queue.owner == "local" {
            generation = UUID(); queue = TelemetryQueue(owner: ""); lastScreen = nil; diagnosticTimes = [:]
            notificationReceipts = NotificationReceiptLedger()
            adapter.reset(); adapter.collection(usageEnabled, diagnosticsEnabled); adapter.identify(nil)
        }
    }
    func record(_ event: ProductEvent, owner: String? = nil) {
        guard usageEnabled, owner == nil || owner == account() else { return }
        reset()
        if event.ops?.name == .dailyCard, queue.dailyDay == day() { return }
        adapter.event(event)
        if let operation = event.ops {
            if operation.name == .dailyCard {
                guard queue.dailyDay != day() else { return }
                queue.dailyDay = day(); firstInsight()
            }
            queue.add(operation, now: now()); storage.save(queue)
            if queue.events.count >= 20 { Task { await self.flush() } }
        }
        if event.name == "answer_received" { firstInsight(); storage.save(queue) }
    }
    func notification(_ context: NotificationAttribution, kind: TelemetryNotificationKind, owner: String) {
        guard usageEnabled, owner == account() else { return }
        reset()
        guard notificationReceipts.insert(context, kind: kind) else { return }
        record(context.event(kind), owner: owner)
    }
    private func firstInsight() {
        guard !queue.firstInsight else { return }
        queue.firstInsight = true; queue.add(OpsEvent(.firstInsight), now: now())
    }
    func screen(_ screen: TelemetryScreen) {
        reset(); guard usageEnabled, lastScreen != screen else { return }
        lastScreen = screen; record(.screen(screen))
    }
    func active(_ value: Bool) {
        reset()
        guard value != foreground else { return }
        foreground = value; lastScreen = nil
        if value && usageEnabled { queue.add(OpsEvent(.sessionStart), now: now()); storage.save(queue) }
    }
    func firstOpen(freshInstall: Bool) {
        let key = "orbitara.telemetry.firstOpenConsidered"
        guard defaults.object(forKey: key) == nil else { return }
        defaults.set(true, forKey: key)
        guard freshInstall, usageEnabled else { return }
        reset(); queue.add(OpsEvent(.firstOpen), now: now()); storage.save(queue)
    }
    func report(_ operation: TelemetryOperation, _ failure: TelemetryFailure, owner: String? = nil) {
        guard diagnosticsEnabled, failure != .cancelled, owner == nil || owner == account() else { return }
        let key = operation.rawValue + ":" + failure.rawValue
        guard diagnosticTimes[key].map({ now().timeIntervalSince($0) >= 60 }) ?? true else { return }
        diagnosticTimes[key] = now(); adapter.error(operation, failure)
    }
    func flush() async {
        reset()
        guard usageEnabled, signedIn(), inFlight == nil, !queue.events.isEmpty, !Task.isCancelled,
              lastSend.map({ now().timeIntervalSince($0) >= 60 }) ?? true else { return }
        let owner = queue.owner, epoch = generation, ticket = UUID()
        let batch = Array(queue.events.prefix(50))
        inFlight = ticket; lastSend = now()
        defer { if inFlight == ticket { inFlight = nil } }
        let status = await send(owner, TelemetryBatch(batch, context: context()))
        guard usageEnabled, generation == epoch, owner == account(), queue.owner == owner, !Task.isCancelled else { return }
        queue.settle(batch, success: status.map { (200..<300).contains($0) } ?? false)
        storage.save(queue)
    }
}
