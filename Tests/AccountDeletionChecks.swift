import Foundation

@MainActor final class DeletionHarness {
    enum Failure: Error { case recentLogin, revoke }
    let flow = AccountDeletionFlow()
    var uid: String? = "reader-A"
    var events: [String] = []
    var cloudOK = true
    var receipt: AccountErasureReceipt = .dataErased
    var duringCloud: (() -> Void)?
    var duringRevoke: (() -> Void)?
    var duringDelete: (() -> Void)?
    var revokeError = false
    var deleteError = false
    var holdCloud = false
    var cloudContinuation: CheckedContinuation<Void, Never>?

    func run() async throws -> AccountDeletionFlow.Outcome {
        try await flow.run(uid: "reader-A", currentAccount: { self.uid }, eraseCloud: { uid in
            self.events.append("cloud:\(uid)")
            self.duringCloud?()
            if self.holdCloud { await withCheckedContinuation { self.cloudContinuation = $0 } }
            return self.cloudOK ? self.receipt : nil
        }, revokeApple: {
            self.events.append("revoke")
            self.duringRevoke?()
            if self.revokeError { throw Failure.revoke }
        }, deleteIdentity: {
            self.events.append("delete:reader-A")
            self.duringDelete?()
            if self.deleteError { throw Failure.recentLogin }
        }, eraseLocal: { self.events.append("files:\($0)") }, endSession: { self.events.append("session:\($0)") })
    }
}

@main enum AccountDeletionChecks {
    static func expect(_ value: Bool, _ message: String = "Deletion check failed") { precondition(value, message) }
    @MainActor static func main() async throws {
        let normal = DeletionHarness()
        expect(try await normal.run() == .success)
        expect(normal.events == ["revoke", "cloud:reader-A", "delete:reader-A", "files:reader-A", "session:reader-A"])

        let listener = DeletionHarness()
        listener.duringDelete = { listener.uid = nil }
        expect(try await listener.run() == .success)
        expect(listener.events.suffix(2) == ["files:reader-A", "session:reader-A"], "Listener sign-out cannot change the cleanup key to local")

        let newReader = DeletionHarness()
        newReader.duringDelete = { newReader.uid = "reader-B" }
        expect(try await newReader.run() == .success)
        expect(newReader.events.last == "files:reader-A" && !newReader.events.contains("session:reader-A"), "Deleting A must not sign out or clear B")

        let authoritative = DeletionHarness(); authoritative.receipt = .accountErased
        authoritative.duringCloud = { authoritative.uid = nil }
        expect(try await authoritative.run() == .success)
        expect(authoritative.events == ["revoke", "cloud:reader-A", "files:reader-A", "session:reader-A"],
               "Server-confirmed Auth deletion must not attempt a second client delete")
        let switchedServer = DeletionHarness(); switchedServer.receipt = .accountErased
        switchedServer.duringCloud = { switchedServer.uid = "reader-B" }
        expect(try await switchedServer.run() == .success)
        expect(switchedServer.events == ["revoke", "cloud:reader-A", "files:reader-A"])

        let changedBefore = DeletionHarness(); changedBefore.uid = "reader-B"
        expect(try await changedBefore.run() == .accountChanged && changedBefore.events.isEmpty)
        let changedDuring = DeletionHarness()
        changedDuring.duringCloud = { changedDuring.uid = "reader-B" }
        expect(try await changedDuring.run() == .accountChanged && changedDuring.events == ["revoke", "cloud:reader-A"])
        let changedRevoke = DeletionHarness()
        changedRevoke.duringRevoke = { changedRevoke.uid = nil }
        expect(try await changedRevoke.run() == .accountChanged && changedRevoke.events == ["revoke"])

        let offline = DeletionHarness(); offline.cloudOK = false
        expect(try await offline.run() == .cloudUnavailable && offline.events == ["revoke", "cloud:reader-A"])
        let recent = DeletionHarness(); recent.deleteError = true
        do { _ = try await recent.run(); preconditionFailure("Expected recent-login failure") }
        catch DeletionHarness.Failure.recentLogin {}
        expect(!recent.events.contains { $0.hasPrefix("files:") || $0.hasPrefix("session:") })
        recent.deleteError = false
        expect(try await recent.run() == .success, "A failed delete must allow retry")

        let revoke = DeletionHarness(); revoke.revokeError = true
        do { _ = try await revoke.run(); preconditionFailure("Expected Apple revoke failure") }
        catch DeletionHarness.Failure.revoke {}
        expect(revoke.events == ["revoke"], "Revoke failure cannot silently delete the identity")

        let doubleTap = DeletionHarness(); doubleTap.holdCloud = true
        let task = Task { try await doubleTap.run() }
        for _ in 0..<1000 { if doubleTap.cloudContinuation != nil { break }; await Task.yield() }
        expect(doubleTap.cloudContinuation != nil)
        expect(try await doubleTap.run() == .inProgress && doubleTap.events == ["revoke", "cloud:reader-A"])
        doubleTap.cloudContinuation?.resume()
        expect(try await task.value == .success)
        print("Account deletion checks passed: fixed UID, listener sign-out, new-account protection, account switches, offline/recent-login/revoke failures, retry and duplicate taps. No real accounts were used.")
    }
}
