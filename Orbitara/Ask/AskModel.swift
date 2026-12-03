import Foundation
import Observation

struct AskMessage: Identifiable {
    var id = UUID()
    let isUser: Bool
    let text: String
    var answer: AskAnswer?
    var deep = false
}
struct AskReadingCompletion: Equatable {
    let owner: String
    let requestID: String
}

struct AskReadingActivity: Equatable {
    enum Phase: Equatable { case preparing, awaitingReply(since: Date) }
    let attempt: UUID
    let deep: Bool
    let hasNatalChart: Bool
    var phase: Phase
}

/// A notice in place of an answer (Android: SystemNoticeCard), with Android's titles.
struct AskNotice {
    enum Kind { case retry, signIn, allowance, dailyCap, configuration, person, personLookup, recovery }
    enum Funding { case question, pro }
    let kind: Kind
    let title: String
    let text: String
    var retryAt: Date? = nil
    var funding: Funding? = nil
}

/// Conversations stay in memory apart from the account's latest recoverable request.
@MainActor @Observable
final class AskModel {
    private static let returnedQuestionMessage = "Orbitara returned the credit for this attempt. Your question is saved if you want to try again."
    static let freeQuestionWordLimit = 300
    // The reading service measures UTF-16, including when the question is sent from iPhone.
    static let maxQuestionLength = 6_000

    static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: \.isWhitespace).count
    }

    enum Measurement {
        case started(owner: String, category: String, length: Int)
        case completed(owner: String, milliseconds: Int, followUp: Bool)
    }
    private let measure: (Measurement) -> Void
    private let recovery: AskRecoveryStore
    init(recovery: AskRecoveryStore? = nil, measure: @escaping (Measurement) -> Void = { _ in }) {
        self.recovery = recovery ?? .live
        self.measure = measure
    }
    var category = "Growth"
    private var storedDraft = ""
    var draft: String {
        get { currentSession ? storedDraft : "" }
        set { guard currentSession else { return }; storedDraft = newValue }
    }
    private var storedHistories: [String: [AskMessage]] = [:]
    private(set) var isLoading = false
    private var storedActivity: AskReadingActivity?
    var readingActivity: AskReadingActivity? { currentSession ? storedActivity : nil }
    private var storedNotice: AskNotice? {
        // A reply that failed is a setback: no review prompt for a while.
        didSet { if storedNotice?.kind == .retry { EngagementStore.shared.noteSetback() } }
    }
    private(set) var isResolvingPerson = false
    private(set) var personRequestID: UUID?
    private var storedCompletion: AskReadingCompletion?
    var completedReading: AskReadingCompletion? { currentSession ? storedCompletion : nil }
    var isPremium: Bool { AccountState.shared.isPremium }
    var questionsAvailable: Int? { AccountState.shared.questionsAvailable }
    var deepAnalysis = false
    private var owner = ""
    private var session: ProfileSessionLease?
    private var generation = UUID()
    private var pending: AskRecoveryRecord?
    private var unsavedReply: AskRecoveryRecord?
    private var recoveryReadFailed = false
    private var notificationConsent: UUID?
    private var task: Task<Void, Never>?
    private var held: HeldQuestion?

    private struct HeldQuestion {
        let id: UUID
        let lease: ProfileSessionLease
        let profile: UserProfile
        let question: String
        let category: String
        let deep: Bool
        let language: String
        let isReread: Bool
    }

    private var currentSession: Bool { owner == AuthService.shared.accountKey && session == ProfileStore.shared.lease }
    var histories: [String: [AskMessage]] { currentSession ? storedHistories : [:] }
    var notice: AskNotice? { currentSession ? storedNotice : nil }
    var isBusy: Bool { isLoading || isResolvingPerson || held != nil }
    var hasPendingRecovery: Bool { currentSession && pending != nil }
    var canContinueAfterFunding: Bool {
        guard hasPendingRecovery, let funding = notice?.funding else { return false }
        switch funding {
        case .question: return (questionsAvailable ?? 0) > 0
        case .pro: return isPremium
        }
    }
    var needsRecoveryAttention: Bool { currentSession && (pending != nil || unsavedReply != nil || recoveryReadFailed) }
    var canStartQuestion: Bool { currentSession && !isBusy && !needsRecoveryAttention }
    var questionAwaitingPerson: String? { currentSession && personRequestID != nil ? held?.question : nil }
    var messages: [AskMessage] { histories[category] ?? [] }
    func reportTarget(for messageID: UUID) -> AnswerReportTarget? {
        guard currentSession, let session else { return nil }
        let conversation = messages
        guard let index = conversation.firstIndex(where: { $0.id == messageID }),
              !conversation[index].isUser, conversation[index].answer != nil,
              !conversation[index].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return AnswerReportTarget(session: session, messageID: messageID.uuidString.lowercased(),
            question: conversation[..<index].last(where: { $0.isUser })?.text ?? "",
            answer: conversation[index].text)
    }
    /// The one-tap deeper read belongs only to the current last, brief answer.
    func deepQuestion(for messageID: UUID) -> String? {
        guard canStartQuestion, let last = messages.last, last.id == messageID,
              !last.isUser, last.answer != nil, !last.deep else { return nil }
        let question = messages.dropLast().last(where: \.isUser)?.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return question?.isEmpty == false ? question : nil
    }

    func submitDeeper(profile: UserProfile, messageID: UUID) {
        guard isPremium, let question = deepQuestion(for: messageID) else { return }
        startQuestion(profile: profile, question: question, isReread: true)
    }
    var followUps: [String] { messages.last?.answer?.followUps ?? [] }

    /// The eraser: clears the conversation and returns Ask to its opening screen, only while
    /// nothing is being asked. Saved readings stay in the Journal (Android: clearConversation).
    func clearConversation() {
        guard canStartQuestion else { return }
        storedHistories = [:]
        storedNotice = nil
    }

    func setCategory(_ value: String) {
        guard canStartQuestion else { return }
        category = value
        storedNotice = nil
    }

    func reset(for account: String) {
        guard owner != account || session != ProfileStore.shared.lease else { return }
        task?.cancel()
        task = nil
        generation = UUID()
        owner = account
        session = ProfileStore.shared.lease
        storedHistories = [:]
        pending = nil
        unsavedReply = nil
        recoveryReadFailed = false
        notificationConsent = nil
        held = nil; personRequestID = nil; isResolvingPerson = false
        storedNotice = nil
        storedDraft = ""
        isLoading = false
        storedActivity = nil
        deepAnalysis = false
        storedCompletion = nil
        AccountState.shared.reset(for: account)
        if AuthService.shared.isSignedIn { loadRecovery() }
    }

    func refreshAccount() async {
        await AccountState.shared.refresh()
    }

    func submit(profile: UserProfile, question: String? = nil) {
        startQuestion(profile: profile, question: question, isReread: false)
    }

    private func startQuestion(profile: UserProfile, question: String?, isReread: Bool) {
        reset(for: AuthService.shared.accountKey)
        guard canStartQuestion else { return }
        let text = (question ?? draft).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        AskSuggestionMemory.remember([text])
        guard canSubmit(profile: profile, text: text, requiresPro: isReread) else { return }
        AskedMemory.shared.record(text)
        let deep = isPremium && (isReread || deepAnalysis)
        let language = ReadingPreferences.language
        if AskPersonAccess.requiresPerson(category: category, question: text), !AskPersonAccess.hasPerson {
            resolvePerson(profile: profile, text: text, deep: deep, language: language, isReread: isReread)
            return
        }
        enqueue(profile: profile, text: text, deep: deep, language: language, isReread: isReread)
    }

    private func loadRecovery() {
        do {
            guard let record = try recovery.read(owner: owner) else {
                recoveryReadFailed = false
                storedNotice = nil
                return
            }
            let payload = record.payload
            let answer: AskAnswer?
            switch record.outcome {
            case .answered(let text):
                let parsed = AskAnswer.parse(text)
                guard !parsed.text.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
                answer = parsed
            case .awaitingReply, .released: answer = nil
            }
            recoveryReadFailed = false
            category = payload.category
            if answer != nil, messages.contains(where: { $0.id == UUID(uuidString: payload.id) }) {
                storedNotice = nil
                return
            }
            if messages.last?.isUser != true || messages.last?.text != payload.question {
                append(AskMessage(isUser: true, text: payload.question), category: category)
            }
            if let answer {
                appendAnswer(answer, payload: payload)
                storedNotice = nil
            } else {
                pending = record
                storedNotice = record.outcome == .released
                    ? AskNotice(kind: .retry, title: "Question returned", text: Self.returnedQuestionMessage)
                    : AskNotice(kind: .retry, title: "Resume your question",
                        text: "Your original question is saved on this iPhone. Choose when to continue.")
            }
        } catch {
            recoveryReadFailed = true
            storedNotice = AskNotice(kind: .recovery, title: "Couldn’t open Ask recovery",
                text: "Unlock your iPhone and try opening the saved question again.")
        }
    }

    func retryRecoveryStorage() {
        guard currentSession, !isBusy else { return }
        if let reply = unsavedReply {
            do {
                try recovery.replace(reply, requestID: reply.payload.id, outcome: .awaitingReply)
                unsavedReply = nil
                storedNotice = nil
            } catch AskRecoveryStore.Failure.changed {
                recoveryChanged()
            } catch { return }
        } else if recoveryReadFailed {
            loadRecovery()
        }
    }

    func removeRecovery(expected lease: ProfileSessionLease) {
        guard session == lease, needsRecoveryAttention, !isBusy else { return }
        do {
            try recovery.remove(owner: owner, requestID: pending?.payload.id ?? unsavedReply?.payload.id)
            pending = nil
            unsavedReply = nil
            recoveryReadFailed = false
            notificationConsent = nil
            storedNotice = nil
        } catch AskRecoveryStore.Failure.changed {
            recoveryChanged()
        } catch {
            storedNotice = AskNotice(kind: .recovery, title: "Couldn’t remove the saved question",
                text: "Try again after unlocking your iPhone.")
        }
    }

    private func recoveryChanged() {
        pending = nil
        unsavedReply = nil
        notificationConsent = nil
        loadRecovery()
    }

    private func canSubmit(profile: UserProfile, text: String, requiresPro: Bool = false) -> Bool {
        guard profile == ProfileStore.shared.profile else {
            storedNotice = AskNotice(kind: .configuration, title: "Your chart changed", text: "Review your latest profile, then send your question again.")
            return false
        }
        guard text.utf16.count <= Self.maxQuestionLength else {
            storedNotice = AskNotice(kind: .configuration, title: "A little shorter", text: "Keep your question to \(Self.maxQuestionLength.formatted()) characters or fewer.")
            return false
        }
        guard isPremium || Self.wordCount(text) <= Self.freeQuestionWordLimit else {
            storedNotice = AskNotice(kind: .configuration, title: "A little shorter", text: "The free plan allows up to \(Self.freeQuestionWordLimit) words per question.")
            return false
        }
        guard AuthService.shared.isSignedIn else {
            storedNotice = AskNotice(kind: .signIn, title: "Sign in to ask", text: "Sign in to ask Orbitara a question. Your readings and questions are tied to your account.")
            return false
        }
        guard isPremium || (!requiresPro && category != "Intimacy") else {
            storedNotice = AskNotice(kind: .allowance, title: "Part of Orbitara Pro", text: "This reading is part of Orbitara Pro.")
            return false
        }
        return true
    }

    private func resolvePerson(profile: UserProfile, text: String, deep: Bool, language: String, isReread: Bool) {
        let request = HeldQuestion(id: UUID(), lease: ProfileStore.shared.lease, profile: profile, question: text,
            category: category, deep: deep, language: language, isReread: isReread)
        held = request; pending = nil; storedNotice = nil; isResolvingPerson = true
        if !isReread { draft = text }
        lookupPerson(request)
    }

    private func lookupPerson(_ request: HeldQuestion) {
        isResolvingPerson = true; storedNotice = nil
        task = Task {
            let confirmed = await AskPersonAccess.refresh()
            guard !Task.isCancelled, held?.id == request.id, request.lease == ProfileStore.shared.lease,
                  currentSession else { return }
            isResolvingPerson = false
            guard canSubmit(profile: request.profile, text: request.question, requiresPro: request.isReread) else { cancelPersonRequest(); return }
            guard confirmed else {
                storedNotice = AskNotice(kind: .personLookup, title: "Let's find your saved details", text: "We couldn't load your person's details. Your question is kept and hasn't been sent. Check your connection and try again.")
                return
            }
            if AskPersonAccess.hasPerson { resumeWithPerson(expectedRequestID: request.id) }
            else {
                storedNotice = AskNotice(kind: .person, title: "Who is this about?", text: "Add their name and birthday so this question can read the two of you together. Your question is kept and hasn't been sent yet.")
                personRequestID = request.id
            }
        }
    }

    func retryPersonLookup() {
        guard let request = held, !isResolvingPerson, !isLoading, currentSession,
              request.lease == ProfileStore.shared.lease else { return }
        guard canSubmit(profile: request.profile, text: request.question, requiresPro: request.isReread) else { cancelPersonRequest(); return }
        if AskPersonAccess.hasPerson { resumeWithPerson(expectedRequestID: request.id) }
        else { lookupPerson(request) }
    }

    func resumeWithPerson(expectedRequestID: UUID? = nil) {
        guard let request = held, expectedRequestID == nil || request.id == expectedRequestID else { return }
        held = nil; personRequestID = nil; isResolvingPerson = false
        guard currentSession, request.lease == ProfileStore.shared.lease, category == request.category,
              AskPersonAccess.hasPerson, canSubmit(profile: request.profile, text: request.question, requiresPro: request.isReread) else { return }
        enqueue(profile: request.profile, text: request.question, deep: request.deep && isPremium,
            language: request.language, isReread: request.isReread)
    }

    func cancelPersonRequest(expectedRequestID: UUID? = nil) {
        guard let request = held, expectedRequestID == nil || request.id == expectedRequestID else { return }
        if isResolvingPerson { task?.cancel() }
        held = nil; personRequestID = nil; isResolvingPerson = false
        if storedNotice?.kind == .person || storedNotice?.kind == .personLookup { storedNotice = nil }
    }

    private func enqueue(profile: UserProfile, text: String, deep: Bool, language: String, isReread: Bool) {
        var history: [[String: String]] = []
        var lastQuestion: String?
        for message in messages {
            if message.isUser { lastQuestion = message.text }
            else if let question = lastQuestion {
                history.append(["q": String(question.prefix(300)), "a": String(message.text.prefix(500))])
                lastQuestion = nil
            }
        }
        let context = AskContext.build(profile)
        let lease = ProfileStore.shared.lease
        let consent = DailyLoopRuntime.questionConsent(expected: lease)
        let requestedCategory = category
        let requestedHistory = Array(history.suffix(4))
        let originalDraft = draft
        let epoch = generation
        let attempt = UUID()
        isLoading = true
        storedActivity = AskReadingActivity(attempt: attempt, deep: deep, hasNatalChart: context.hasNatalChart, phase: .preparing)
        storedNotice = nil
        task = Task {
            let fullContext = await context.includingTransits()
            guard !Task.isCancelled, epoch == generation, currentSession, category == requestedCategory else {
                finishReading(attempt: attempt, epoch: epoch)
                return
            }
            guard canSubmit(profile: profile, text: text, requiresPro: isReread) else {
                if !isReread, draft == originalDraft { draft = text }
                finishReading(attempt: attempt, epoch: epoch)
                return
            }
            let payload = AskRequestPayload(id: attempt.uuidString.lowercased(), question: text, name: profile.name,
                category: requestedCategory, deep: deep && isPremium, history: requestedHistory, language: language,
                context: fullContext, hasNatalChart: context.hasNatalChart)
            let record = AskRecoveryRecord(owner: lease.owner, payload: payload)
            guard savePending(record) else {
                if !isReread, draft == originalDraft { draft = text }
                finishReading(attempt: attempt, epoch: epoch)
                return
            }
            notificationConsent = consent
            measure(.started(owner: lease.owner, category: requestedCategory, length: text.count))
            append(AskMessage(isUser: true, text: text), category: requestedCategory)
            if !isReread {
                if draft == originalDraft { draft = "" }
                deepAnalysis = false
            }
            sendPending(attempt: attempt)
        }
    }

    func retry() {
        guard currentSession else { reset(for: AuthService.shared.accountKey); return }
        guard !isBusy, var pending, (storedNotice?.retryAt ?? .distantPast) <= .now else { return }
        // A new ID is safe only after the server returns the original question or quota unit.
        if case .released = pending.outcome {
            let previous = pending
            pending.payload.id = UUID().uuidString.lowercased()
            pending.outcome = .awaitingReply
            guard savePending(pending, replacing: previous) else { return }
        }
        sendPending()
    }

    private func savePending(_ record: AskRecoveryRecord, replacing previous: AskRecoveryRecord? = nil) -> Bool {
        do {
            if let previous {
                try recovery.replace(record, requestID: previous.payload.id, outcome: previous.outcome)
            } else {
                try recovery.begin(record)
            }
            pending = record
            return true
        } catch AskRecoveryStore.Failure.changed {
            recoveryChanged()
            return false
        } catch {
            storedNotice = AskNotice(kind: pending == nil ? .configuration : .retry,
                title: "Couldn’t save your question",
                text: "Unlock your iPhone and try again.")
            return false
        }
    }

    private func sendPending(attempt: UUID = UUID()) {
        let epoch = generation
        guard let pending, let lease = session, (try? recovery.matches(pending)) == true else {
            recoveryChanged()
            finishReading(attempt: attempt, epoch: epoch)
            return
        }
        let payload = pending.payload
        let consent = notificationConsent
        isLoading = true
        storedActivity = AskReadingActivity(attempt: attempt, deep: payload.deep,
            hasNatalChart: payload.hasNatalChart, phase: .preparing)
        storedNotice = nil
        task = Task {
            defer { finishReading(attempt: attempt, epoch: epoch) }
            guard pending.owner == AuthService.shared.accountKey, lease == ProfileStore.shared.lease, AuthService.shared.isSignedIn,
                  !Task.isCancelled, epoch == generation else { return }
            guard await AuthService.shared.idToken() != nil else {
                guard epoch == generation, pending.owner == AuthService.shared.accountKey, lease == ProfileStore.shared.lease, !Task.isCancelled else { return }
                storedNotice = AskNotice(kind: .retry, title: "Couldn't complete that", text: "We couldn't connect to your account. Check your connection, then tap Retry.")
                return
            }
            guard epoch == generation, !Task.isCancelled, pending.owner == AuthService.shared.accountKey,
                  lease == ProfileStore.shared.lease, AuthService.shared.isSignedIn else { return }
            let sentAt = Date()
            storedActivity?.phase = .awaitingReply(since: sentAt)
            let response = await BackendClient.send("ask", method: "POST", json: payload.body, timeout: 65,
                expectedAccount: pending.owner, shouldSend: { (try? self.recovery.matches(pending)) == true })
            guard !Task.isCancelled, epoch == generation, pending.owner == AuthService.shared.accountKey,
                  lease == ProfileStore.shared.lease, AuthService.shared.isSignedIn else { return }
            guard let response else {
                guard (try? recovery.matches(pending)) == true else { recoveryChanged(); return }
                storedNotice = AskNotice(kind: .retry, title: "No reply yet", text: "Check your connection, then try the same question again.")
                return
            }
            let json = (try? JSONSerialization.jsonObject(with: response.data) as? [String: Any]) ?? [:]
            if let account = json["account"] as? [String: Any] { AccountState.shared.apply(account) }
            let retryAt: Date? = {
                guard response.status == 429 || response.status == 503 else { return nil }
                let header = response.retryAfterSeconds.flatMap { $0 > 0 ? Double($0) : nil }
                let body = (json["retryAfterMs"] as? Double).flatMap { $0.isFinite && $0 > 0 ? ceil($0 / 1000) : nil }
                return (header ?? body).map { Date().addingTimeInterval(min($0, Double(Int32.max))) }
            }()
            if (response.status == 409 || response.status == 503),
               json["code"] as? String == "ask_released", json["requestId"] as? String == payload.id {
                var released = pending
                released.outcome = .released
                guard savePending(released, replacing: pending) else { return }
                storedNotice = AskNotice(kind: .retry, title: "Question returned",
                    text: Self.returnedQuestionMessage, retryAt: retryAt)
                return
            }
            switch response.status {
            case 200 ... 299:
                let text = json["responseText"] as? String ?? ""
                let answer = AskAnswer.parse(text)
                guard !answer.text.isEmpty else {
                    storedNotice = AskNotice(kind: .retry, title: "Taking a moment", text: "The reply didn’t come through. Try the same question again in a moment.")
                    return
                }
                var completed = pending
                completed.outcome = .answered(text)
                completed.payload = AskRequestPayload(id: payload.id, question: payload.question, name: "",
                    category: payload.category, deep: payload.deep, history: [], language: "", context: "", hasNatalChart: false)
                do { try recovery.replace(completed, requestID: payload.id, outcome: pending.outcome) }
                catch {
                    unsavedReply = completed
                    storedNotice = AskNotice(kind: .recovery, title: "Your reply is here",
                        text: "Try saving it again to keep it when you reopen Ask.")
                }
                appendAnswer(answer, payload: payload)
                storedCompletion = AskReadingCompletion(owner: pending.owner, requestID: payload.id)
                let currentQuestion = String(payload.question.prefix(300)).trimmingCharacters(in: .whitespacesAndNewlines)
                let followUp = payload.history.last?["q"].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) != currentQuestion } ?? false
                measure(.completed(owner: pending.owner, milliseconds: Int(Date().timeIntervalSince(sentAt) * 1000), followUp: followUp))
                self.pending = nil
                notificationConsent = nil
                finishReading(attempt: attempt, epoch: epoch)
                await DailyLoopRuntime.recordQuestion(payload.question, category: payload.category,
                    followUp: answer.followUps.first, expected: lease, revision: consent)
            case 401:
                storedNotice = AskNotice(kind: .retry, title: "Couldn't complete that", text: "We couldn't confirm it's you. Try again; if it keeps happening, sign out and back in.")
            case 402:
                storedNotice = AskNotice(kind: .allowance, title: "You're out of questions",
                    text: "Your question is saved. Add a one-time pack or see Pro plans to continue.", funding: .question)
            case 403:
                if json["code"] as? String == "deep_pro_required" {
                    storedNotice = AskNotice(kind: .allowance, title: "Part of Orbitara Pro",
                        text: "Deep Reading requires Pro. Your question is saved, and you haven’t used a question.", funding: .pro)
                } else {
                    storedNotice = AskNotice(kind: .allowance, title: "Part of Orbitara Pro",
                        text: "This reading is part of Orbitara Pro.", funding: .pro)
                }
            case 409:
                storedNotice = AskNotice(kind: .retry, title: "Reply unavailable", text: "Try again in a moment to check for the original reply.")
            case 429:
                let capped = json["code"] as? String == "pro_daily_cap"
                storedNotice = AskNotice(kind: capped ? .dailyCap : .retry, title: capped ? "Today's questions are used" : "Taking a moment", text: capped
                    ? "You’ve used today’s Pro questions. They reset at midnight, or you can add a one-time pack."
                    : "A few requests came in close together. Your question is saved.", retryAt: capped ? nil : retryAt,
                    funding: capped ? .question : nil)
            default:
                storedNotice = AskNotice(kind: .retry, title: "Taking a moment", text: "The reply service is busy. Your question is saved.", retryAt: retryAt)
            }
        }
    }

    private func appendAnswer(_ answer: AskAnswer, payload: AskRequestPayload) {
        append(AskMessage(id: UUID(uuidString: payload.id) ?? UUID(), isUser: false, text: answer.text, answer: answer,
                          deep: answer.readingDepth.map { $0 == .deep } ?? payload.deep),
               category: payload.category)
    }

    private func finishReading(attempt: UUID, epoch: UUID) {
        guard epoch == generation, storedActivity?.attempt == attempt else { return }
        storedActivity = nil
        isLoading = false
        task = nil
    }

    #if DEBUG
    /// A finished conversation for store screenshots; debug builds only.
    func showDemo(question: String, answer: String, category: String, live: Bool = false) {
        self.category = category
        let parsed = AskAnswer.parse(answer)
        guard live else {
            append(AskMessage(isUser: true, text: question), category: category)
            append(AskMessage(isUser: false, text: parsed.text, answer: parsed), category: category)
            return
        }
        // Store recordings: the question arrives, the real reading state shows, then the answer.
        let epoch = generation
        let attempt = UUID()
        task = Task {
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled, generation == epoch, currentSession else { return }
            append(AskMessage(isUser: true, text: question), category: category)
            isLoading = true
            storedActivity = AskReadingActivity(attempt: attempt, deep: false, hasNatalChart: true, phase: .awaitingReply(since: .now))
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled, generation == epoch, currentSession else { return }
            finishReading(attempt: attempt, epoch: epoch)
            append(AskMessage(isUser: false, text: parsed.text, answer: parsed), category: category)
        }
    }
    #endif

    private func append(_ message: AskMessage, category: String) {
        storedHistories[category, default: []].append(message)
        storedHistories[category] = Array((storedHistories[category] ?? []).suffix(40))
    }

}
