import Foundation

// Fakes for platform boundaries only. The actual report state machine is compiled below.
@MainActor final class AuthService {
    static let shared = AuthService()
    var accountKey = "reader"
    var isSignedIn = true
}
@MainActor final class AccountState {
    static let shared = AccountState()
    var applications = 0
    @discardableResult func refresh() async -> Bool { true }
    func apply(_ json: [String: Any]) { applications += 1 }
}
@MainActor enum ReportArchive {
    struct Entry { let document: ReportDocument }
    static var saved: ReportDocument?
    static func load(key: String, uid: String) -> Entry? { saved.map(Entry.init) }
    static func save(document: ReportDocument, key: String, uid: String) -> Bool { saved = document; return true }
    static func remove(key: String, uid: String) { saved = nil }
}
@MainActor enum BackendClient {
    struct Response { let status: Int; let data: Data }
    static var replies: [Response?] = []
    static var modes: [String] = []
    static var kinds: [String] = []
    static var onRequest: (() -> Void)?
    static func send(_ path: String, method: String, json: [String: Any], timeout: TimeInterval, expectedAccount: String?) async -> Response? {
        precondition(path == "report-writing" && method == "POST")
        precondition(expectedAccount == AuthService.shared.accountKey, "Report facts must stay bound to their original account")
        precondition(ReportKind(rawValue: json["kind"] as! String) != nil && json["version"] as? Int == 1)
        kinds.append(json["kind"] as! String)
        modes.append(json["mode"] as! String)
        let callback = onRequest
        onRequest = nil
        callback?()
        precondition(!replies.isEmpty, "Unexpected request")
        return replies.removeFirst()
    }
}
@MainActor struct PreparedCompatibilityReport: PreparedReport {
    var kind: ReportKind = .compatibility
    let facts: ReportDocument
    let payload: [String: Any] = [:]
    let key = "fixture"
    var preview: ReportDocument { facts.preview }
    static func document(facts: ReportDocument, prose: [String: Any]?) -> ReportDocument? { facts }
    func document(prose: [String: Any]?) -> ReportDocument? { facts }
}

@main
enum ReportModelChecks {
    @MainActor static func main() async throws {
        let fixture = try JSONDecoder().decode(ReportDocument.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        let prepared = PreparedCompatibilityReport(facts: fixture)
        func reply(_ status: Int, _ json: [String: Any]) -> BackendClient.Response {
            BackendClient.Response(status: status, data: try! JSONSerialization.data(withJSONObject: json))
        }
        func reset() {
            AuthService.shared.accountKey = "reader"
            ReportArchive.saved = nil
            BackendClient.modes = []
            BackendClient.kinds = []
            BackendClient.replies = []
            AccountState.shared.applications = 0
        }
        let locked = reply(200, ["unlocked": false])
        let unlocked = reply(200, ["unlocked": true])
        let written = reply(200, ["prose": ["openingTitle": "Personal writing"], "account": [:]])

        reset()
        let preview = WrittenReportModel(prepared)
        BackendClient.replies = [locked]
        await preview.checkStatus()
        precondition(BackendClient.modes == ["status"] && !preview.unlocked && preview.statusKnown)
        await preview.write(allowSpend: false)
        precondition(BackendClient.modes == ["status"] && !preview.canExport)
        BackendClient.replies = [written]
        await preview.write(allowSpend: true)
        precondition(BackendClient.modes == ["status", "write"] && preview.canExport)
        precondition(ReportArchive.saved != nil && AccountState.shared.applications == 1)

        reset()
        let reopen = WrittenReportModel(prepared)
        BackendClient.replies = [unlocked, written]
        await reopen.checkStatus()
        precondition(reopen.canExport && BackendClient.modes == ["status", "write"])

        reset()
        let failed = WrittenReportModel(prepared)
        BackendClient.replies = [locked]
        await failed.checkStatus()
        BackendClient.replies = [reply(503, ["account": [:]]), unlocked]
        await failed.write(allowSpend: true)
        precondition(failed.unlocked && failed.statusKnown && !failed.canExport)
        BackendClient.replies = [written]
        await failed.write(allowSpend: false)
        precondition(failed.canExport && BackendClient.modes == ["status", "write", "status", "write"])

        reset()
        let limit = WrittenReportModel(prepared)
        BackendClient.replies = [unlocked, reply(409, ["code": "report_limit_reached"]), unlocked]
        await limit.checkStatus()
        precondition(limit.writingLimitReached && !limit.canExport)
        await limit.write(allowSpend: true)
        precondition(BackendClient.modes.count == 3)

        reset()
        let noAllowance = WrittenReportModel(prepared)
        BackendClient.replies = [locked]
        await noAllowance.checkStatus()
        BackendClient.replies = [reply(402, ["account": [:]]), locked]
        await noAllowance.write(allowSpend: true)
        precondition(!noAllowance.unlocked && !noAllowance.canExport && noAllowance.statusKnown)

        reset()
        let stale = WrittenReportModel(prepared)
        BackendClient.replies = [locked]
        await stale.checkStatus()
        BackendClient.replies = [written]
        BackendClient.onRequest = { AuthService.shared.accountKey = "another-reader" }
        await stale.write(allowSpend: true)
        precondition(!stale.canExport && ReportArchive.saved == nil && AccountState.shared.applications == 0)

        reset()
        let cancelled = WrittenReportModel(prepared)
        BackendClient.replies = [locked]
        await cancelled.checkStatus()
        BackendClient.replies = [written]
        BackendClient.onRequest = { cancelled.cancel() }
        await cancelled.write(allowSpend: true)
        precondition(!cancelled.canExport && ReportArchive.saved == nil)

        reset()
        ReportArchive.saved = fixture
        let offline = WrittenReportModel(prepared)
        BackendClient.replies = [nil]
        await offline.checkStatus()
        precondition(offline.canExport && !offline.statusKnown)
        BackendClient.replies = [locked]
        await offline.checkStatus()
        precondition(!offline.canExport && offline.document.sections.count == 2 && ReportArchive.saved == nil)

        reset()
        let ambiguous = WrittenReportModel(prepared)
        BackendClient.replies = [locked]
        await ambiguous.checkStatus()
        BackendClient.replies = [nil, nil]
        await ambiguous.write(allowSpend: true)
        precondition(!ambiguous.statusKnown && !ambiguous.canExport)
        await ambiguous.write(allowSpend: true)
        precondition(BackendClient.modes == ["status", "write", "status"])
        for kind in [ReportKind.natal, .year2027] {
            reset()
            let url = URL(fileURLWithPath: CommandLine.arguments[1]).deletingLastPathComponent().appendingPathComponent(kind.rawValue + ".json")
            let personalFixture = try JSONDecoder().decode(ReportDocument.self, from: Data(contentsOf: url))
            let personal = WrittenReportModel(PreparedCompatibilityReport(kind: kind, facts: personalFixture))
            BackendClient.replies = [locked]
            await personal.checkStatus()
            await personal.write(allowSpend: true)
            precondition(BackendClient.modes == ["status"], "An allowance cannot unlock a personal report")
            BackendClient.replies = [unlocked, written]
            await personal.checkStatus()
            precondition(personal.canExport && BackendClient.modes == ["status", "status", "write"])
            precondition(BackendClient.kinds.allSatisfy { $0 == kind.rawValue })
        }
        print("Report state checks passed: preview never spends, confirmed unlock, free reopen/retry, limits, offline cache, ambiguous replies, cancellation and account isolation.")
    }
}
