import Foundation

@main enum AccountSignOutChecks {
    enum Failure: Error { case keychain }
    static func expect(_ value: Bool, _ message: String = "Sign-out check failed") { precondition(value, message) }

    @MainActor static func main() throws {
        var current: String? = "reader-A"
        var events: [String] = []
        var fails = true
        func attempt(expected: String = "reader-A") throws -> AccountSignOutFlow.Outcome {
            try AccountSignOutFlow.run(expectedAccount: expected, currentAccount: { current }, signOut: {
                events.append("identity")
                if fails { throw Failure.keychain }
                current = nil
            }, clearLocal: { events.append("clear:\($0)") })
        }

        do { _ = try attempt(); preconditionFailure("Expected Keychain failure") }
        catch Failure.keychain {}
        expect(current == "reader-A" && events == ["identity"],
                     "A failed logout must keep the account and all local data")

        events = []; fails = false
        expect(try attempt() == .success)
        expect(current == nil && events == ["identity", "clear:reader-A"],
                     "Credential removal must precede local cleanup for the captured account")
        events = []
        expect(try attempt() == .accountChanged && events.isEmpty,
                     "A repeated logout cannot erase anonymous/local data")

        current = "reader-B"
        expect(try attempt() == .accountChanged && events.isEmpty && current == "reader-B",
                     "An old reader's logout cannot sign out the new account")
        expect(try attempt(expected: "") == .accountChanged && events.isEmpty)

        current = "reader-A"
        let switched = try AccountSignOutFlow.run(expectedAccount: "reader-A", currentAccount: { current },
            signOut: { current = "reader-B" }, clearLocal: { events.append("clear:\($0)") })
        expect(switched == .accountChanged && events.isEmpty && current == "reader-B",
                     "Defensively reject a session replaced during credential removal")

        current = "reader-A"
        let unchanged = try AccountSignOutFlow.run(expectedAccount: "reader-A", currentAccount: { current },
            signOut: {}, clearLocal: { events.append("clear:\($0)") })
        expect(unchanged == .accountChanged && events.isEmpty,
                     "A gateway that reports success but retains a credential cannot clear local data")
        print("Account sign-out checks passed: Keychain failure, retry, credential-before-data ordering, repeated attempts and changed-account protection. No real account was used.")
    }
}
