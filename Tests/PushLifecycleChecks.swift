import Foundation

@MainActor private final class LifecycleHarness {
    var pending = false
    var automatic: [Bool] = []
    var tokenCalls = 0, deleteCalls = 0
    var pauseLookup = false, pauseDelete = true
    var lookupContinuation: CheckedContinuation<String?, Never>?
    var deleteContinuation: CheckedContinuation<Bool, Never>?
    var events: [String] = []
    func make() -> PushTokenLifecycle {
        PushTokenLifecycle(pending: pending, persist: { self.pending = $0 }, automatic: { self.automatic.append($0) }, lookup: {
            self.tokenCalls += 1; self.events.append("lookup")
            if self.pauseLookup { return await withCheckedContinuation { self.lookupContinuation = $0 } }
            return "fresh-token"
        }, delete: {
            self.deleteCalls += 1; self.events.append("delete")
            if self.pauseDelete { return await withCheckedContinuation { self.deleteContinuation = $0 } }
            return true
        })
    }
    func wait(_ predicate: () -> Bool) async {
        for _ in 0..<1000 { if predicate() { return }; await Task.yield() }
        preconditionFailure("Expected operation did not start")
    }
    func finishDelete(_ result: Bool) { let value = deleteContinuation!; deleteContinuation = nil; value.resume(returning: result) }
}

@main enum PushLifecycleChecks {
    @MainActor static func main() async {
        let h = LifecycleHarness(), lifecycle: PushTokenLifecycle
        lifecycle = h.make()
        lifecycle.start(); lifecycle.start()
        precondition(h.automatic == [false], "Startup must disable automatic generation once")
        lifecycle.activate(); lifecycle.activate()
        precondition(h.automatic == [false, true], "Repeated callbacks must not recursively reactivate the SDK")
        h.pauseLookup = true
        let oldLookup = Task { await lifecycle.token() }
        await h.wait { h.lookupContinuation != nil }
        lifecycle.revoke(immediately: false)
        precondition(h.pending && lifecycle.requiresRevocation && h.automatic.last == false)
        let blockedToken = await lifecycle.token()
        precondition(blockedToken == nil)
        let deletion = Task { await lifecycle.prepare() }
        for _ in 0..<20 { await Task.yield() }
        precondition(h.deleteCalls == 0, "Token deletion must wait for the old SDK lookup")
        h.lookupContinuation!.resume(returning: "old-token"); h.lookupContinuation = nil
        let oldValue = await oldLookup.value
        precondition(oldValue == nil, "A late lookup must not escape the revocation barrier")
        await h.wait { h.deleteContinuation != nil }
        lifecycle.activate()
        precondition(h.automatic.last == false)
        h.finishDelete(false)
        let failedDeletion = await deletion.value
        precondition(!failedDeletion && h.pending && lifecycle.requiresRevocation)
        precondition(h.events == ["lookup", "delete"])

        // Recreate the lifecycle using the persisted flag, as after an offline logout/relaunch.
        let restarted = h.make()
        restarted.start(); restarted.activate()
        precondition(h.automatic.last == false)
        let first = Task { await restarted.prepare() }
        await h.wait { h.deleteContinuation != nil }
        let second = Task { await restarted.prepare() }
        restarted.revoke(immediately: false)
        for _ in 0..<20 { await Task.yield() }
        precondition(h.deleteCalls == 2, "Concurrent cleanup requests must share one SDK deletion")
        h.finishDelete(true)
        let firstReady = await first.value, secondReady = await second.value
        precondition(firstReady && secondReady)
        precondition(!h.pending && !restarted.requiresRevocation && h.automatic.last == false)
        restarted.activate(); restarted.activate()
        precondition(h.automatic.last == true && h.automatic.filter { $0 }.count == 2)

        // Actual registration model: a new account cannot upload or activate while cleanup is pending.
        h.pauseLookup = false
        restarted.revoke(immediately: false)
        var owner: String? = "reader-B", cache = "revoked-token", writes: [(String, String)] = []
        var activations = 0
        let store = PushRegistrationStore(owner: { owner }, permission: { true }, token: { await restarted.token() },
            upload: { writes.append(($0, $1)) }, prepare: { await restarted.prepare() },
            activate: { activations += 1; restarted.activate() }, providedIsCurrent: { $0 == cache })
        let registration = Task { await store.refresh(providedToken: "revoked-token") }
        await h.wait { h.deleteContinuation != nil }
        precondition(writes.isEmpty && activations == 0)
        cache = "fresh-token"
        h.finishDelete(true)
        await registration.value
        precondition(writes.count == 1 && writes[0].0 == "reader-B" && writes[0].1 == "fresh-token")
        precondition(activations == 1, "A stale delegate token must be replaced by a fresh SDK lookup")

        restarted.revoke(immediately: false)
        writes = []; activations = 0
        let switched = Task { await store.refresh() }
        await h.wait { h.deleteContinuation != nil }
        owner = "reader-C"
        h.finishDelete(true); await switched.value
        precondition(writes.isEmpty && activations == 0, "An account change during cleanup must not activate or upload for the old account")
        print("Push lifecycle checks passed: durable revocation, offline retry, lookup/deletion ordering, coalescing, idempotent activation, stale delegate replacement and account-transfer barriers. All SDK/transport operations are fake.")
    }
}
