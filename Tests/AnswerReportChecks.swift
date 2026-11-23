import Foundation

@MainActor private final class ReportHarness {
    var session = ProfileSessionLease(owner: "reader-a", epoch: UUID())
    var payloads: [AnswerReportPayload] = []
    var leases: [ProfileSessionLease] = []
    var replies: [CheckedContinuation<Bool, Never>] = []
    func send(_ payload: AnswerReportPayload, _ session: ProfileSessionLease) async -> Bool {
        payloads.append(payload); leases.append(session)
        return await withCheckedContinuation { replies.append($0) }
    }
}

@main enum AnswerReportChecks {
    @MainActor static func main() async throws {
        let harness = ReportHarness()
        func target(answer: String = "The completed reading.", question: String = "My original question.",
                    messageID: String = "message-id") -> AnswerReportTarget {
            .init(session: harness.session, messageID: messageID, question: question, answer: answer)
        }
        func model(_ value: AnswerReportTarget? = nil) -> AnswerReportModel {
            AnswerReportModel(target: value ?? target(), appVersion: "1.0", currentSession: { harness.session }, send: harness.send)
        }
        let rules = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
        let reportRules = rules.components(separatedBy: "match /answer_reports/{reportId} {")[1]
            .components(separatedBy: "function journalWritable()")[0]
        expect(reportRules.contains("allow read, update, delete: if false"))
        expect(reportRules.contains("createdAt == request.time"))
        expect(reportRules.contains("exists(/databases/$(database)/documents/users/$(userId))"))
        expect(reportRules.contains("data.get('status', 'active') != 'deleted'"))
        func cap(_ field: String) -> Int {
            let line = reportRules.split(separator: "\n").first {
                ($0.contains("data.\(field)") || $0.contains("data.get('\(field)', '')")) && $0.contains("size() <= ")
            }!
            return Int(line.components(separatedBy: "size() <= ").last!.prefix(while: \.isNumber))!
        }
        expect(Set(AnswerReportReason.allCases.map(\.rawValue)) == ["harmful", "wrong", "not_me", "other"])
        for reason in AnswerReportReason.allCases { expect(reportRules.contains("'\(reason.rawValue)'")) }
        let family = "👨‍👩‍👧‍👦"
        let large = target(answer: String(repeating: "a", count: 9000), question: String(repeating: "q", count: 3000), messageID: String(repeating: "m", count: 150))
        let payload = AnswerReportPayload(target: large, reason: .wrong, note: String(repeating: family, count: 100), appVersion: String(repeating: "v", count: 50))!
        expect(Set(payload.fields.keys) == ["reason", "note", "answer", "question", "messageId", "appVersion"])
        for key in ["note", "answer", "question", "messageId", "appVersion"] {
            expect(payload.fields[key]!.utf16.count <= cap(key))
        }
        expect(payload.note == String(repeating: family, count: 500 / family.utf16.count))
        expect(AnswerReportPayload.prefix("e\u{301}x", limit: 1).isEmpty)
        expect(AnswerReportPayload(target: target(answer: " \n"), reason: .other, note: "", appVersion: "1") == nil)
        expect(AnswerReportPayload(target: target(messageID: ""), reason: .other, note: "", appVersion: "1") == nil)

        let draft = model()
        await draft.submit()
        expect(harness.payloads.isEmpty && !draft.canSubmit, "A report needs an explicit reason")
        draft.reason = .wrong; draft.note = "  Please check this part.  "
        let first = Task { await draft.submit() }
        await wait { harness.replies.count == 1 }
        expect(draft.phase == .sending && !draft.canSubmit)
        expect(harness.payloads[0].note == "Please check this part.")
        expect(harness.payloads[0].question == "My original question." && harness.leases[0] == harness.session)
        draft.reason = .harmful; draft.note = "Changed during send"
        await draft.submit()
        expect(harness.payloads.count == 1 && draft.reason == .wrong)
        harness.replies[0].resume(returning: false); await first.value
        expect(draft.phase == .failed && draft.canSubmit && draft.note == "  Please check this part.  ")
        draft.reason = .notMe; draft.note = "A different detail."
        let retry = Task { await draft.submit() }
        await wait { harness.replies.count == 2 }
        expect(harness.payloads[1].reason == .notMe && harness.payloads[1].note == "A different detail.")
        harness.replies[1].resume(returning: true); await retry.value
        expect(draft.phase == .sent && !draft.canSubmit)
        await draft.submit(); expect(harness.payloads.count == 2)

        let stale = model(); stale.reason = .harmful; stale.note = "Private note"
        let oldSession = harness.session
        let late = Task { await stale.submit() }
        await wait { harness.replies.count == 3 }
        harness.session = .init(owner: "reader-b", epoch: UUID())
        expect(stale.phase == .closed && stale.reason == nil && stale.note.isEmpty)
        harness.session = .init(owner: oldSession.owner, epoch: UUID())
        harness.replies[2].resume(returning: true); await late.value
        expect(stale.phase == .closed && !stale.canSubmit, "A/B/A must not accept the old acknowledgement")

        let closed = model(); closed.reason = .other; closed.note = "Private draft"
        let closing = Task { await closed.submit() }
        await wait { harness.replies.count == 4 }
        closed.close()
        harness.replies[3].resume(returning: true); await closing.value
        expect(closed.phase == .closed && closed.note.isEmpty && !closed.canSubmit)
        let cancelled = model(); cancelled.reason = .wrong
        let cancelling = Task { await cancelled.submit() }
        await wait { harness.replies.count == 5 }
        cancelling.cancel(); harness.replies[4].resume(returning: true); await cancelling.value
        expect(cancelled.phase == .closed && !cancelled.canSubmit)
        print("Answer report checks passed: current rule limits/reasons, Unicode boundaries, explicit submission, frozen data, duplicate suppression, failure/retry, acknowledgement, close/cancel and account epochs. Fake writes only.")
    }

    @MainActor private static func wait(_ condition: () -> Bool) async {
        for _ in 0..<1000 { if condition() { return }; await Task.yield() }
        preconditionFailure("Report transport did not start")
    }
    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String = "Answer report check failed",
                               file: StaticString = #file, line: UInt = #line) {
        precondition(condition(), message, file: file, line: line)
    }
}
