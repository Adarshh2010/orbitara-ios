import Foundation

@MainActor final class AuthService {
    static let shared = AuthService()
    var accountKey = "reader"
    var isSignedIn = true
    var token: String? = "fake-token"
    var onToken: (() -> Void)?
    func idToken() async -> String? {
        let action = onToken; onToken = nil; action?()
        await Task.yield()
        return token
    }
}
@MainActor final class AccountState {
    static let shared = AccountState()
    var isPremium = false
    var questionsAvailable: Int? = 3
    var applied = 0
    func reset(for account: String) { applied = 0 }
    func refresh() async {}
    func apply(_ json: [String: Any]) { applied += 1 }
}
@MainActor enum ReadingPreferences { static var language = "English" }
@MainActor enum AskContext {
    static var context = "frozen verified context"
    static func build(_ profile: UserProfile) -> String { context }
}
@MainActor enum BackendClient {
    struct Response { let status: Int; let data: Data }
    static var requests: [[String: Any]] = []
    static var replies: [Response?] = []
    static var onSend: (() -> Void)?
    static func send(_ path: String, method: String, json: [String: Any], timeout: TimeInterval, expectedAccount: String?) async -> Response? {
        precondition(path == "ask" && method == "POST" && timeout == 65)
        precondition(expectedAccount == AuthService.shared.accountKey && AuthService.shared.isSignedIn)
        precondition(UUID(uuidString: json["requestId"] as! String) != nil)
        requests.append(json)
        let action = onSend; onSend = nil; action?()
        precondition(!replies.isEmpty)
        return replies.removeFirst()
    }
}

@main enum AskModelChecks {
    @MainActor static func main() async {
        let profile = UserProfile(name: "Asha", birthDay: 15, birthMonth: 6, birthYear: "1998")
        func reply(_ status: Int, text: String = "A reading") -> BackendClient.Response {
            .init(status: status, data: try! JSONSerialization.data(withJSONObject: ["responseText": text, "account": ["questionsAvailable": 2]]))
        }
        func fresh(measure: @escaping (AskModel.Measurement) -> Void = { _ in }) -> AskModel {
            AuthService.shared.accountKey = "reader"; AuthService.shared.isSignedIn = true
            AuthService.shared.token = "fake-token"; AuthService.shared.onToken = nil
            AccountState.shared.isPremium = false; AccountState.shared.questionsAvailable = 3
            BackendClient.requests = []; BackendClient.replies = []; BackendClient.onSend = nil
            ReadingPreferences.language = "English"; AskContext.context = "frozen verified context"
            let model = AskModel(measure: measure); model.reset(for: "reader"); return model
        }
        func finish(_ model: AskModel) async {
            for _ in 0..<1000 { if !model.isLoading { return }; await Task.yield() }
            preconditionFailure("Ask did not finish")
        }

        // A lost response retries the same paid intent, including language, facts and request ID.
        var startedMeasurements = 0, completedMeasurements = 0
        let retry = fresh { measurement in
            switch measurement {
            case .started(let owner, _, let length): precondition(owner == "reader" && length > 0); startedMeasurements += 1
            case .completed(let owner, let milliseconds): precondition(owner == "reader" && milliseconds >= 0); completedMeasurements += 1
            }
        }
        BackendClient.replies = [nil, reply(200)]
        retry.draft = "  What should I focus on?  "
        retry.submit(profile: profile); retry.submit(profile: profile)
        await finish(retry)
        precondition(BackendClient.requests.count == 1 && retry.messages.count == 1 && retry.draft.isEmpty)
        precondition(retry.notice?.kind == .retry)
        precondition(retry.completedReading == nil, "A failed request is not a completed reading")
        precondition(startedMeasurements == 1 && completedMeasurements == 0, "A failed Ask must not report an answer")
        let body = BackendClient.requests[0]
        ReadingPreferences.language = "Hindi"; AskContext.context = "changed profile facts"
        retry.deepAnalysis = true
        retry.retry(); retry.retry()
        await finish(retry)
        precondition(BackendClient.requests.count == 2 && retry.messages.count == 2)
        precondition(NSDictionary(dictionary: body).isEqual(to: BackendClient.requests[1]))
        precondition(retry.messages.last?.text == "A reading" && retry.notice == nil)
        precondition(retry.completedReading == AskReadingCompletion(owner: "reader", requestID: body["requestId"] as! String))
        retry.retry()
        precondition(BackendClient.requests.count == 2, "A completed question cannot be retried")
        let completion = retry.completedReading
        retry.retry(); precondition(retry.completedReading == completion, "A retry cannot emit another completed moment")
        precondition(startedMeasurements == 1 && completedMeasurements == 1, "Ask retries must report one intent and one real completion")

        // Cancel/reset must also protect the window before the Task first gets CPU time.
        let queued = fresh(); queued.draft = "Private question"
        queued.submit(profile: profile)
        AuthService.shared.accountKey = "other"; queued.reset(for: "other")
        await Task.yield()
        precondition(BackendClient.requests.isEmpty && queued.messages.isEmpty && !queued.isLoading)

        // Token lookup can suspend; no request may leave if the account changes during it.
        let tokenRace = fresh()
        AuthService.shared.onToken = { AuthService.shared.accountKey = "other" }
        tokenRace.submit(profile: profile, question: "Private facts")
        await finish(tokenRace)
        precondition(BackendClient.requests.isEmpty && AccountState.shared.applied == 0)
        tokenRace.reset(for: "other")

        // A response from the previous account cannot update either messages or allowance.
        let responseRace = fresh()
        BackendClient.replies = [reply(200, text: "Previous reader's answer")]
        BackendClient.onSend = {
            AuthService.shared.accountKey = "other"
            responseRace.reset(for: "other")
        }
        responseRace.submit(profile: profile, question: "Private facts")
        await finish(responseRace)
        precondition(responseRace.messages.isEmpty && AccountState.shared.applied == 0)
        precondition(responseRace.completedReading == nil, "A previous account's answer cannot trigger a milestone")

        let beforeRetry = fresh(); BackendClient.replies = [nil]
        beforeRetry.submit(profile: profile, question: "Private retry")
        await finish(beforeRetry)
        AuthService.shared.accountKey = "other"
        beforeRetry.retry(); await finish(beforeRetry)
        precondition(BackendClient.requests.count == 1, "A pending body belongs to its original account")

        let unsigned = fresh(); AuthService.shared.isSignedIn = false
        unsigned.submit(profile: profile, question: "A question")
        precondition(unsigned.notice?.kind == .signIn && BackendClient.requests.isEmpty)
        let intimacy = fresh(); intimacy.setCategory("Intimacy")
        intimacy.submit(profile: profile, question: "A question")
        precondition(intimacy.notice?.kind == .allowance && BackendClient.requests.isEmpty)
        let long = fresh()
        long.submit(profile: profile, question: Array(repeating: "word", count: 301).joined(separator: " "))
        precondition(long.notice?.kind == .configuration && BackendClient.requests.isEmpty)

        for (status, kind) in [(401, AskNotice.Kind.retry), (402, .allowance), (403, .allowance), (409, .retry), (429, .retry), (503, .retry)] {
            let model = fresh(); BackendClient.replies = [reply(status)]
            model.submit(profile: profile, question: "A question")
            await finish(model)
            precondition(model.messages.count == 1 && model.notice?.kind == kind)
        }

        // History remains separated by topic and bounded to the last four completed turns.
        let history = fresh(); AccountState.shared.isPremium = true; history.deepAnalysis = true
        BackendClient.replies = (0..<6).map { reply(200, text: "Answer \($0)") }
        for i in 0..<6 {
            history.submit(profile: profile, question: "Question \(i)")
            await finish(history)
        }
        let sentHistory = BackendClient.requests.last!["history"] as! [[String: String]]
        precondition(sentHistory.count == 4 && sentHistory.first?["q"] == "Question 1")
        precondition(BackendClient.requests.last!["depth"] as? String == "deep")
        history.setCategory("Love"); precondition(history.messages.isEmpty)
        history.setCategory("Growth"); precondition(history.messages.count == 12)
        print("Ask model checks passed: frozen retries, duplicate sends, account races, gates, notices and topic history.")
    }
}
