import Foundation

@MainActor final class EngagementStore {
    static let shared = EngagementStore()
    func noteSetback() {}
}

@MainActor enum AskSuggestionMemory {
    static func remember(_ questions: [String]) {}
}

@MainActor final class AskedMemory {
    static let shared = AskedMemory()
    func record(_ question: String) {}
}

@MainActor enum DailyLoopRuntime {
    static var onRecord: (() -> Void)?
    static func questionConsent(expected: ProfileSessionLease) -> UUID? { nil }
    static func recordQuestion(_ text: String, category: String, followUp: String?, expected: ProfileSessionLease,
                               revision: UUID?) async {
        let action = onRecord; onRecord = nil; action?()
    }
}

@MainActor final class AuthService {
    static let shared = AuthService()
    var accountKey = "reader" { didSet { if oldValue != accountKey { ProfileStore.shared.epoch = UUID() } } }
    var isSignedIn = true
    var token: String? = "fake-token"
    var onToken: (() -> Void)?
    func idToken() async -> String? {
        let action = onToken; onToken = nil; action?()
        await Task.yield()
        return token
    }
}
@MainActor final class ProfileStore {
    static let shared = ProfileStore()
    var epoch = UUID()
    var profile: UserProfile?
    var lease: ProfileSessionLease { .init(owner: AuthService.shared.accountKey, epoch: epoch) }
}
@MainActor enum AskPersonAccess {
    static var hasPerson = false
    static var needed = Set<String>()
    static var refreshes = 0
    static var succeeds = true
    static var hold = false
    static var onRefresh: (() -> Void)?
    static var waiting: [CheckedContinuation<Void, Never>] = []
    static func requiresPerson(category: String, question: String) -> Bool { needed.contains(question) || category == "Partner" || category == "Compatibility" }
    static func refresh() async -> Bool {
        refreshes += 1
        let result = succeeds
        let action = onRefresh; onRefresh = nil; action?()
        if hold { await withCheckedContinuation { waiting.append($0) } }
        else { await Task.yield() }
        return result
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
    struct Prepared {
        let text: String
        let hasNatalChart: Bool
        @MainActor func includingTransits() async -> String {
            if AskContext.hold { await withCheckedContinuation { AskContext.waiting = $0 } }
            return text
        }
    }
    static var context = "frozen verified context"
    static var hasNatalChart = false
    static var hold = false
    static var waiting: CheckedContinuation<Void, Never>?
    static func build(_ profile: UserProfile) -> Prepared { .init(text: context, hasNatalChart: hasNatalChart) }
}
@MainActor enum BackendClient {
    struct Response {
        let status: Int
        let data: Data
        var retryAfterSeconds: Int? = nil
    }
    static var requests: [[String: Any]] = []
    static var replies: [Response?] = []
    static var onSend: (() -> Void)?
    static func send(_ path: String, method: String, json: [String: Any], timeout: TimeInterval, expectedAccount: String?,
                     shouldSend: () -> Bool = { true }) async -> Response? {
        guard shouldSend() else { return nil }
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
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ask-fixture-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        func storage() -> AskRecoveryStore { AskRecoveryStore(directory: root.appendingPathComponent(UUID().uuidString)) }
        func reply(_ status: Int, text: String = "A reading") -> BackendClient.Response {
            .init(status: status, data: try! JSONSerialization.data(withJSONObject: ["responseText": text, "account": ["questionsAvailable": 2]]))
        }
        func fresh(recovery: AskRecoveryStore? = nil, measure: @escaping (AskModel.Measurement) -> Void = { _ in }) -> AskModel {
            precondition(AskPersonAccess.waiting.isEmpty, "The preceding lookup fixture must finish before reset")
            precondition(AskContext.waiting == nil, "The preceding timing fixture must finish before reset")
            AuthService.shared.accountKey = "reader"; AuthService.shared.isSignedIn = true
            AuthService.shared.token = "fake-token"; AuthService.shared.onToken = nil
            AccountState.shared.isPremium = false; AccountState.shared.questionsAvailable = 3
            BackendClient.requests = []; BackendClient.replies = []; BackendClient.onSend = nil
            ReadingPreferences.language = "English"; AskContext.context = "frozen verified context"
            AskContext.hasNatalChart = false; AskContext.hold = false; DailyLoopRuntime.onRecord = nil
            ProfileStore.shared.epoch = UUID(); ProfileStore.shared.profile = profile
            AskPersonAccess.hasPerson = false; AskPersonAccess.needed = []; AskPersonAccess.refreshes = 0
            AskPersonAccess.succeeds = true
            AskPersonAccess.hold = false; AskPersonAccess.onRefresh = nil
            let model = AskModel(recovery: recovery ?? storage(), measure: measure); model.reset(for: "reader"); return model
        }
        func finish(_ model: AskModel) async {
            for _ in 0..<1000 { if !model.isLoading { return }; await Task.yield() }
            preconditionFailure("Ask did not finish")
        }
        func personLookup(_ model: AskModel, line: Int = #line) async {
            let deadline = ContinuousClock.now.advanced(by: .seconds(3))
            while ContinuousClock.now < deadline { if !model.isResolvingPerson { return }; try? await Task.sleep(for: .milliseconds(1)) }
            preconditionFailure("Person lookup did not finish at check line \(line)")
        }
        func waitPerson(_ count: Int) async {
            for _ in 0..<1000 { if AskPersonAccess.waiting.count == count { return }; await Task.yield() }
            preconditionFailure("Fake person lookup not reached")
        }
        func waitTiming() async -> CheckedContinuation<Void, Never> {
            for _ in 0..<1000 {
                if let waiting = AskContext.waiting { AskContext.waiting = nil; return waiting }
                await Task.yield()
            }
            preconditionFailure("Fake transit calculation not reached")
        }

        // A lost response retries the same paid intent, including language, facts and request ID.
        var startedMeasurements = 0, completedMeasurements = 0
        let retry = fresh { measurement in
            switch measurement {
            case .started(let owner, _, let length): precondition(owner == "reader" && length > 0); startedMeasurements += 1
            case .completed(let owner, let milliseconds, let followUp):
                precondition(owner == "reader" && milliseconds >= 0 && !followUp)
                completedMeasurements += 1
            }
        }
        BackendClient.replies = [nil, reply(200)]
        AskContext.hasNatalChart = true
        BackendClient.onSend = {
            guard case .awaitingReply = retry.readingActivity?.phase else { preconditionFailure("Expected a waiting state") }
            precondition(retry.readingActivity?.hasNatalChart == true)
        }
        retry.draft = "  What should I focus on?  "
        retry.submit(profile: profile); retry.submit(profile: profile)
        let firstAttempt = retry.readingActivity?.attempt
        precondition(retry.readingActivity?.phase == .preparing && firstAttempt != nil)
        await finish(retry)
        precondition(BackendClient.requests.count == 1 && retry.messages.count == 1 && retry.draft.isEmpty)
        precondition(retry.notice?.kind == .retry && retry.readingActivity == nil)
        precondition(retry.completedReading == nil, "A failed request is not a completed reading")
        precondition(startedMeasurements == 1 && completedMeasurements == 0, "A failed Ask must not report an answer")
        let body = BackendClient.requests[0]
        ReadingPreferences.language = "Hindi"; AskContext.context = "changed profile facts"
        AskContext.hasNatalChart = false
        retry.deepAnalysis = true
        retry.retry(); retry.retry()
        precondition(retry.readingActivity?.attempt != firstAttempt && retry.readingActivity?.hasNatalChart == true
                     && retry.readingActivity?.deep == false)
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

        let releasedWithWait = fresh()
        BackendClient.onSend = {
            let id = BackendClient.requests.last!["requestId"] as! String
            BackendClient.replies = [.init(status: 503, data: Data("{\"code\":\"ask_released\",\"requestId\":\"\(id)\"}".utf8), retryAfterSeconds: 5)]
        }
        releasedWithWait.submit(profile: profile, question: "What should I focus on?")
        await finish(releasedWithWait)
        precondition(releasedWithWait.notice?.retryAt != nil && releasedWithWait.notice?.text.contains("returned the credit") == true)
        releasedWithWait.retry()
        precondition(BackendClient.requests.count == 1, "A returned request must respect the retry delay")

        let released = fresh()
        BackendClient.onSend = {
            let id = BackendClient.requests.last!["requestId"] as! String
            BackendClient.replies = [.init(status: 503, data: Data("{\"code\":\"ask_released\",\"requestId\":\"\(id)\"}".utf8))]
        }
        released.submit(profile: profile, question: "What should I focus on?")
        await finish(released)
        precondition(released.notice?.title == "Question returned")
        var releasedBody = BackendClient.requests[0]
        let originalID = releasedBody.removeValue(forKey: "requestId") as! String
        ReadingPreferences.language = "Hindi"; AskContext.context = "updated context"
        BackendClient.replies = [nil, reply(200)]
        released.retry()
        await finish(released)
        var retryBody = BackendClient.requests[1]
        let newID = retryBody.removeValue(forKey: "requestId") as! String
        precondition(newID != originalID && NSDictionary(dictionary: releasedBody).isEqual(to: retryBody))
        released.retry()
        await finish(released)
        precondition(BackendClient.requests[2]["requestId"] as? String == newID && released.messages.count == 2)

        let mismatched = fresh()
        BackendClient.replies = [
            .init(status: 409, data: Data("{\"code\":\"ask_released\",\"requestId\":\"another-request\"}".utf8)),
            reply(200),
        ]
        mismatched.submit(profile: profile, question: "What should I focus on?")
        await finish(mismatched)
        precondition(mismatched.notice?.title == "Reply unavailable")
        mismatched.retry()
        await finish(mismatched)
        precondition(BackendClient.requests[0]["requestId"] as? String == BackendClient.requests[1]["requestId"] as? String)

        let interruptedStore = storage()
        let interrupted = fresh(recovery: interruptedStore)
        AccountState.shared.isPremium = true
        interrupted.deepAnalysis = true
        BackendClient.replies = [nil]
        BackendClient.onSend = {
            let saved = try! interruptedStore.read(owner: "reader")!
            precondition(NSDictionary(dictionary: saved.payload.body).isEqual(to: BackendClient.requests.last!),
                         "The authorized body must reach disk before transport")
        }
        interrupted.submit(profile: profile, question: "An interrupted question")
        await finish(interrupted)
        let interruptedBody = BackendClient.requests[0]
        let reopened = fresh(recovery: interruptedStore)
        precondition(reopened.messages.count == 1 && reopened.hasPendingRecovery && BackendClient.requests.isEmpty)
        reopened.submit(profile: profile, question: "Another question")
        precondition(BackendClient.requests.isEmpty && reopened.messages.count == 1)
        ReadingPreferences.language = "Hindi"
        AskContext.context = "changed after reopening"
        BackendClient.replies = [reply(200, text: "Recovered answer")]
        reopened.retry()
        await finish(reopened)
        precondition(NSDictionary(dictionary: interruptedBody).isEqual(to: BackendClient.requests[0]))
        let answerID = reopened.messages.last!.id
        let reopenedAnswer = fresh(recovery: interruptedStore)
        precondition(reopenedAnswer.messages.map(\.text) == ["An interrupted question", "Recovered answer"])
        precondition(reopenedAnswer.messages.last?.id == answerID && reopenedAnswer.completedReading == nil)
        precondition(reopenedAnswer.messages.last?.deep == true, "The restored answer keeps its reading depth")
        precondition((try! interruptedStore.read(owner: "reader"))?.payload.context == "")
        precondition(reopenedAnswer.canStartQuestion && BackendClient.requests.isEmpty)
        let recoveredReport = reopenedAnswer.reportTarget(for: answerID)
        precondition(recoveredReport?.question == "An interrupted question" && recoveredReport?.answer == "Recovered answer")
        AuthService.shared.accountKey = "different-account"; reopenedAnswer.reset(for: "different-account")
        precondition(reopenedAnswer.messages.isEmpty && !reopenedAnswer.hasPendingRecovery)
        precondition(reopenedAnswer.reportTarget(for: answerID) == nil)

        let returnedStore = storage()
        let returned = fresh(recovery: returnedStore)
        BackendClient.onSend = {
            let id = BackendClient.requests.last!["requestId"] as! String
            BackendClient.replies = [.init(status: 409, data: Data("{\"code\":\"ask_released\",\"requestId\":\"\(id)\"}".utf8))]
        }
        returned.submit(profile: profile, question: "A returned question")
        await finish(returned)
        let returnedID = BackendClient.requests[0]["requestId"] as! String
        let reopenedReturn = fresh(recovery: returnedStore)
        BackendClient.replies = [reply(200)]
        reopenedReturn.retry()
        await finish(reopenedReturn)
        precondition(BackendClient.requests[0]["requestId"] as? String != returnedID)

        let corruptStore = storage()
        let corruptFile = QuestionCheckoutStorage(directory: corruptStore.directory)
        try! corruptFile.write(Data("unreadable".utf8), owner: "reader")
        let corrupt = fresh(recovery: corruptStore)
        precondition(corrupt.notice?.kind == .recovery && !corrupt.canStartQuestion)
        corrupt.submit(profile: profile, question: "Keep the existing file")
        precondition(BackendClient.requests.isEmpty && (try! corruptFile.read(owner: "reader")) == Data("unreadable".utf8))
        corrupt.removeRecovery(expected: .init(owner: "reader", epoch: UUID()))
        precondition(!corrupt.canStartQuestion, "A stale confirmation cannot remove a recovery")
        corrupt.removeRecovery(expected: ProfileStore.shared.lease)
        precondition(corrupt.canStartQuestion && (try! corruptFile.read(owner: "reader")) == nil)

        let sharedStore = storage()
        let firstWindow = fresh(recovery: sharedStore)
        let secondWindow = AskModel(recovery: sharedStore)
        secondWindow.reset(for: "reader")
        BackendClient.replies = [nil]
        firstWindow.submit(profile: profile, question: "First window")
        await finish(firstWindow)
        secondWindow.submit(profile: profile, question: "Second window")
        await finish(secondWindow)
        precondition(BackendClient.requests.count == 1 && secondWindow.hasPendingRecovery)
        precondition(secondWindow.messages.first?.text == "First window", "An unresolved record cannot be overwritten")
        AuthService.shared.onToken = { try! sharedStore.remove(owner: "reader") }
        firstWindow.retry()
        await finish(firstWindow)
        precondition(BackendClient.requests.count == 1 && firstWindow.canStartQuestion,
                     "An attempt removed during authorization must not reach transport")

        let next = fresh()
        BackendClient.replies = [reply(200, text: "First reply"), reply(200, text: "Second reply")]
        DailyLoopRuntime.onRecord = {
            precondition(!next.isLoading && next.readingActivity == nil)
            next.submit(profile: profile, question: "Next question")
            BackendClient.onSend = {
                precondition(next.isLoading && next.readingActivity != nil,
                             "A completed attempt must not clear a newer request's progress")
            }
        }
        next.submit(profile: profile, question: "First question")
        await finish(next)
        precondition(next.messages.count == 4 && next.messages.last?.text == "Second reply")
        let firstReport = next.reportTarget(for: next.messages[1].id)
        let secondReport = next.reportTarget(for: next.messages[3].id)
        precondition(firstReport?.question == "First question" && firstReport?.answer == "First reply")
        precondition(secondReport?.question == "Next question" && secondReport?.answer == "Second reply")
        precondition(firstReport?.session == ProfileStore.shared.lease)
        precondition(next.reportTarget(for: next.messages[0].id) == nil, "User messages are not AI answers to report")

        // Cancel/reset must also protect the window before the Task first gets CPU time.
        let queued = fresh(); queued.draft = "Private question"
        queued.submit(profile: profile)
        AuthService.shared.accountKey = "other"; queued.reset(for: "other")
        await Task.yield()
        precondition(BackendClient.requests.isEmpty && queued.messages.isEmpty && !queued.isLoading)

        let timingStore = storage()
        let timing = fresh(recovery: timingStore)
        AskContext.hold = true
        AskContext.context = "Chart and computed transit dates"
        BackendClient.replies = [nil, reply(200)]
        timing.submit(profile: profile, question: "When does this period end?")
        let timingReady = await waitTiming()
        precondition(timing.readingActivity?.phase == .preparing && !timing.canStartQuestion)
        precondition(BackendClient.requests.isEmpty && (try! timingStore.read(owner: "reader")) == nil)
        timing.draft = "My next question"
        AskContext.context = "A later calculation"
        timingReady.resume()
        await finish(timing)
        precondition(timing.draft == "My next question" && timing.hasPendingRecovery)
        precondition(BackendClient.requests[0]["systemOverride"] as? String == "Chart and computed transit dates")
        timing.retry()
        await finish(timing)
        precondition(NSDictionary(dictionary: BackendClient.requests[0]).isEqual(to: BackendClient.requests[1]))

        let editedStore = storage()
        let editedDuringTiming = fresh(recovery: editedStore)
        AskContext.hold = true
        editedDuringTiming.submit(profile: profile, question: "What comes next?")
        let oldTiming = await waitTiming()
        var updatedProfile = profile
        updatedProfile.birthTime = "18:25"
        ProfileStore.shared.profile = updatedProfile
        oldTiming.resume()
        await finish(editedDuringTiming)
        precondition(editedDuringTiming.notice?.kind == .configuration && editedDuringTiming.draft == "What comes next?")
        precondition(BackendClient.requests.isEmpty && (try! editedStore.read(owner: "reader")) == nil)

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
        let fullDraft = Array(repeating: "word", count: 301).joined(separator: "\u{00A0}")
        long.draft = fullDraft
        long.submit(profile: profile)
        precondition(long.notice?.kind == .configuration && BackendClient.requests.isEmpty && long.draft == fullDraft)
        AccountState.shared.isPremium = true
        BackendClient.replies = [reply(200)]
        long.submit(profile: profile)
        await finish(long)
        precondition(BackendClient.requests.first?["prompt"] as? String == fullDraft, "Pro must send the whole draft without rewriting it")
        let unicode = fresh()
        AccountState.shared.isPremium = true
        unicode.submit(profile: profile, question: String(repeating: "👩🏾‍🚀", count: 1_000))
        precondition(unicode.notice?.kind == .configuration && BackendClient.requests.isEmpty)

        let expiredDeep = fresh()
        AccountState.shared.isPremium = true
        expiredDeep.deepAnalysis = true
        let proRequired = try! JSONSerialization.data(withJSONObject: ["code": "deep_pro_required"])
        BackendClient.replies = [.init(status: 403, data: proRequired), reply(200)]
        BackendClient.onSend = { AccountState.shared.isPremium = false }
        expiredDeep.submit(profile: profile, question: "What comes next for my career?")
        await finish(expiredDeep)
        precondition(expiredDeep.hasPendingRecovery)
        precondition(expiredDeep.notice?.text.contains("you haven’t used a question") == true)
        precondition(!expiredDeep.canContinueAfterFunding)
        AccountState.shared.isPremium = true
        precondition(expiredDeep.canContinueAfterFunding)
        expiredDeep.retry()
        await finish(expiredDeep)
        precondition(BackendClient.requests.count == 2)
        precondition(BackendClient.requests.allSatisfy { $0["depth"] as? String == "deep" })
        precondition(BackendClient.requests[0]["requestId"] as? String == BackendClient.requests[1]["requestId"] as? String)

        for (status, kind) in [(401, AskNotice.Kind.retry), (402, .allowance), (403, .allowance), (409, .retry), (429, .retry), (503, .retry)] {
            let model = fresh(); BackendClient.replies = [reply(status)]
            model.submit(profile: profile, question: "A question")
            await finish(model)
            precondition(model.messages.count == 1 && model.notice?.kind == kind)
        }

        let capped = fresh()
        AccountState.shared.isPremium = true
        AccountState.shared.questionsAvailable = 0
        BackendClient.replies = [.init(status: 429, data: Data(#"{"code":"pro_daily_cap"}"#.utf8))]
        capped.submit(profile: profile, question: "Keep my original question")
        await finish(capped)
        precondition(capped.notice?.kind == .dailyCap && capped.hasPendingRecovery)
        precondition(capped.notice?.retryAt == nil)
        precondition(!capped.canContinueAfterFunding)

        let topUp = fresh()
        AccountState.shared.questionsAvailable = 0
        BackendClient.replies = [reply(402), reply(200)]
        topUp.submit(profile: profile, question: "Keep the question I opened the wallet for")
        await finish(topUp)
        precondition(topUp.hasPendingRecovery && !topUp.canContinueAfterFunding)
        AccountState.shared.questionsAvailable = 4
        precondition(topUp.canContinueAfterFunding && BackendClient.requests.count == 1,
                     "Adding questions must wait for the reader to continue")
        topUp.retry(); await finish(topUp)
        precondition(BackendClient.requests.count == 2)
        precondition(BackendClient.requests[0]["requestId"] as? String == BackendClient.requests[1]["requestId"] as? String)
        precondition(BackendClient.requests[0]["prompt"] as? String == BackendClient.requests[1]["prompt"] as? String)
        precondition(topUp.completedReading != nil && !topUp.hasPendingRecovery)

        let throttled = fresh()
        BackendClient.replies = [.init(status: 429, data: Data("{}".utf8), retryAfterSeconds: 1), reply(200)]
        throttled.submit(profile: profile, question: "Keep this question")
        await finish(throttled)
        precondition(throttled.notice?.retryAt != nil && throttled.hasPendingRecovery)
        precondition(throttled.notice?.text == "A few requests came in close together. Your question is saved.")
        throttled.retry()
        precondition(BackendClient.requests.count == 1, "A tap during Retry-After must not send")
        try? await Task.sleep(for: .milliseconds(1100))
        throttled.retry()
        await finish(throttled)
        precondition(BackendClient.requests.count == 2)
        precondition(BackendClient.requests[0]["requestId"] as? String == BackendClient.requests[1]["requestId"] as? String)

        // History remains separated by topic and bounded to the last four completed turns.
        let history = fresh(); AccountState.shared.isPremium = true; history.deepAnalysis = true
        BackendClient.replies = (0..<6).map { reply(200, text: "Answer \($0)") }
        for i in 0..<6 {
            history.submit(profile: profile, question: "Question \(i)")
            await finish(history)
        }
        let sentHistory = BackendClient.requests.last!["history"] as! [[String: String]]
        precondition(sentHistory.count == 4 && sentHistory.first?["q"] == "Question 1")
        precondition(BackendClient.requests.first!["depth"] as? String == "deep")
        precondition(BackendClient.requests.last!["depth"] as? String == "brief" && !history.deepAnalysis, "Deep applies to one sent question")
        history.setCategory("Love"); precondition(history.messages.isEmpty)
        history.setCategory("Growth"); precondition(history.messages.count == 12)

        var followUpMeasurements: [Bool] = []
        let reread = fresh {
            if case .completed(_, _, let followUp) = $0 { followUpMeasurements.append(followUp) }
        }
        AccountState.shared.isPremium = true
        BackendClient.replies = [reply(200), reply(200), reply(200), reply(200)]
        reread.submit(profile: profile, question: "What is holding me back at work?")
        await finish(reread)
        let briefID = reread.messages.last!.id
        let draft = "What do I need from a new role?"
        reread.draft = draft
        reread.submitDeeper(profile: profile, messageID: UUID())
        precondition(!reread.isBusy && BackendClient.requests.count == 1)
        reread.submitDeeper(profile: profile, messageID: briefID)
        precondition(reread.draft == draft && !reread.deepAnalysis)
        await finish(reread)
        precondition(BackendClient.requests.last?["depth"] as? String == "deep" && reread.draft == draft)
        precondition(BackendClient.requests.last?["prompt"] as? String == "What is holding me back at work?")
        precondition(reread.deepQuestion(for: briefID) == nil && reread.deepQuestion(for: reread.messages.last!.id) == nil)
        reread.submit(profile: profile)
        await finish(reread)
        precondition(BackendClient.requests.last?["depth"] as? String == "brief")
        reread.deepAnalysis = true
        reread.submitDeeper(profile: profile, messageID: reread.messages.last!.id)
        await finish(reread)
        precondition(BackendClient.requests.last?["depth"] as? String == "deep" && reread.deepAnalysis)
        precondition(followUpMeasurements == [false, false, true, false], "Re-reading the same question is not a new follow-up")

        let generalLove = fresh(); generalLove.setCategory("Love")
        BackendClient.replies = [reply(200)]
        generalLove.submit(profile: profile, question: "When will I get married?")
        await finish(generalLove)
        precondition(AskPersonAccess.refreshes == 0 && BackendClient.requests.count == 1)

        let specific = "Is my boyfriend serious?"
        var heldStarts = 0
        let held = fresh { if case .started = $0 { heldStarts += 1 } }
        AccountState.shared.isPremium = true; held.deepAnalysis = true; held.setCategory("Love")
        AskPersonAccess.needed = [specific]
        held.submit(profile: profile, question: specific)
        held.submit(profile: profile, question: "Duplicate tap"); held.retry()
        await personLookup(held)
        precondition(held.personRequestID != nil && held.notice?.kind == .person && held.isBusy)
        precondition(held.messages.isEmpty && BackendClient.requests.isEmpty && heldStarts == 0 && held.draft == specific)
        held.setCategory("Growth"); precondition(held.category == "Love")
        let heldID = held.personRequestID
        held.resumeWithPerson(expectedRequestID: UUID()); held.cancelPersonRequest(expectedRequestID: UUID())
        precondition(held.personRequestID == heldID && held.isBusy, "An old editor callback cannot consume a newer held question")
        AskPersonAccess.hasPerson = true; AskContext.context = "facts include the newly saved person"
        ReadingPreferences.language = "Hindi"; held.deepAnalysis = false
        BackendClient.replies = [reply(200)]
        held.resumeWithPerson(); held.resumeWithPerson()
        await finish(held)
        precondition(BackendClient.requests.count == 1 && heldStarts == 1 && held.messages.count == 2)
        precondition(BackendClient.requests[0]["prompt"] as? String == specific)
        precondition(BackendClient.requests[0]["category"] as? String == "Love")
        precondition(BackendClient.requests[0]["systemOverride"] as? String == "facts include the newly saved person")
        precondition(BackendClient.requests[0]["depth"] as? String == "deep" && BackendClient.requests[0]["language"] as? String == "English")

        let found = fresh(); AskPersonAccess.needed = [specific]
        AskPersonAccess.onRefresh = { AskPersonAccess.hasPerson = true }
        BackendClient.replies = [reply(200)]
        found.submit(profile: profile, question: specific)
        await personLookup(found); await finish(found)
        precondition(BackendClient.requests.count == 1 && found.personRequestID == nil && found.notice == nil)

        let canceled = fresh(); AskPersonAccess.needed = [specific]; AskPersonAccess.hold = true
        canceled.submit(profile: profile, question: specific)
        await waitPerson(1)
        canceled.cancelPersonRequest()
        AskPersonAccess.waiting.removeFirst().resume()
        for _ in 0..<20 { await Task.yield() }
        canceled.resumeWithPerson()
        precondition(!canceled.isBusy && canceled.personRequestID == nil && canceled.draft == specific && BackendClient.requests.isEmpty)

        let unavailable = fresh(); AskPersonAccess.needed = [specific]; AskPersonAccess.succeeds = false
        unavailable.submit(profile: profile, question: specific); await personLookup(unavailable)
        precondition(unavailable.personRequestID == nil && unavailable.notice?.kind == .personLookup && BackendClient.requests.isEmpty && unavailable.draft == specific)
        AskPersonAccess.succeeds = true; AskPersonAccess.onRefresh = { AskPersonAccess.hasPerson = true }
        BackendClient.replies = [reply(200)]
        unavailable.retryPersonLookup(); unavailable.retryPersonLookup()
        await personLookup(unavailable); await finish(unavailable)
        precondition(BackendClient.requests.count == 1 && unavailable.personRequestID == nil && AskPersonAccess.refreshes == 2)

        let replaced = fresh(); AskPersonAccess.needed = [specific]; AskPersonAccess.hold = true
        replaced.submit(profile: profile, question: specific); await waitPerson(1)
        replaced.cancelPersonRequest()

        replaced.submit(profile: profile, question: specific); await waitPerson(2)
        AskPersonAccess.waiting.removeFirst().resume()
        for _ in 0..<20 { await Task.yield() }
        precondition(replaced.isResolvingPerson && replaced.personRequestID == nil)
        AskPersonAccess.waiting.removeFirst().resume(); await personLookup(replaced)
        precondition(replaced.personRequestID != nil && BackendClient.requests.isEmpty)
        replaced.cancelPersonRequest()

        let lookupEdited = fresh(); AskPersonAccess.needed = [specific]; AskPersonAccess.hold = true
        lookupEdited.submit(profile: profile, question: specific); await waitPerson(1)
        var editedWhileLooking = profile; editedWhileLooking.birthTime = "18:25"
        ProfileStore.shared.profile = editedWhileLooking
        AskPersonAccess.waiting.removeFirst().resume(); await personLookup(lookupEdited)
        precondition(!lookupEdited.isBusy && lookupEdited.notice?.kind == .configuration && lookupEdited.personRequestID == nil && BackendClient.requests.isEmpty)

        let editorChanged = fresh(); AskPersonAccess.needed = [specific]
        editorChanged.submit(profile: profile, question: specific); await personLookup(editorChanged)
        AskPersonAccess.hasPerson = true
        var changedProfile = profile; changedProfile.name = "Edited profile"
        ProfileStore.shared.profile = changedProfile
        editorChanged.resumeWithPerson()
        precondition(BackendClient.requests.isEmpty && editorChanged.notice?.kind == .configuration && editorChanged.draft == specific)

        let oldLookup = fresh(); AskPersonAccess.needed = [specific]; AskPersonAccess.hold = true
        oldLookup.submit(profile: profile, question: specific); await waitPerson(1)
        AuthService.shared.accountKey = "other"; AuthService.shared.accountKey = "reader"
        AskPersonAccess.hasPerson = true; AskPersonAccess.waiting.removeFirst().resume()
        for _ in 0..<20 { await Task.yield() }
        precondition(oldLookup.personRequestID == nil && BackendClient.requests.isEmpty && oldLookup.draft.isEmpty && oldLookup.histories.isEmpty)
        oldLookup.reset(for: "reader")
        precondition(!oldLookup.isBusy)

        let oldReply = fresh(); BackendClient.replies = [reply(200, text: "Old session's answer")]
        BackendClient.onSend = { AuthService.shared.accountKey = "other"; AuthService.shared.accountKey = "reader" }
        oldReply.submit(profile: profile, question: "A question")
        await finish(oldReply)
        precondition(oldReply.messages.isEmpty && oldReply.histories.isEmpty && oldReply.notice == nil && oldReply.completedReading == nil && AccountState.shared.applied == 0)

        let entitlement = fresh(); AccountState.shared.isPremium = true; entitlement.setCategory("Intimacy")
        AskPersonAccess.needed = [specific]
        entitlement.submit(profile: profile, question: specific); await personLookup(entitlement)
        AskPersonAccess.hasPerson = true; AccountState.shared.isPremium = false
        entitlement.resumeWithPerson()
        precondition(BackendClient.requests.isEmpty && entitlement.notice?.kind == .allowance)
        print("Ask model checks passed: frozen retries, single-question depth, specific-person lookup/hold/resume/cancel, no premature metering, late lookup replacement, profile/entitlement rechecks, A/B/A session isolation, gates, notices and topic history. Fake accounts/transport only.")
    }
}
