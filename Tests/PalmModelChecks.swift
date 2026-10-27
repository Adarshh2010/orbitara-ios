import Foundation

@MainActor final class AuthService {
    static let shared = AuthService()
    var accountKey = "reader"
    var isSignedIn = true
}
@MainActor final class AccountState {
    static let shared = AccountState()
    var applications = 0
    func apply(_ json: [String: Any]) { applications += 1 }
}
@MainActor enum PalmSessionStore {
    static var sessions: [String: PalmSession] = [:]
    static var failSave = false
    static func load(uid: String) -> PalmSession? { sessions[uid].flatMap { $0.isUsable(owner: uid) ? $0 : nil } }
    static func save(_ value: PalmSession) -> Bool {
        guard !failSave else { return false }
        sessions[value.owner] = value; return true
    }
    static func clear(uid: String) { sessions[uid] = nil }
}
@MainActor enum PalmReadingBridge {
    static func parse(_ data: Data) -> PalmReading? { try? JSONDecoder().decode(PalmReading.self, from: data) }
}
@MainActor enum BackendClient {
    struct Response { let status: Int; let data: Data }
    static var replies: [Response?] = []
    static var bodies: [[String: Any]] = []
    static var onRequest: (() -> Void)?
    static func send(_ path: String, method: String, json: [String: Any], timeout: TimeInterval, expectedAccount: String?) async -> Response? {
        precondition(expectedAccount == AuthService.shared.accountKey)
        precondition(path == "palmistry" && method == "POST" && timeout == 65)
        precondition(UUID(uuidString: json["requestId"] as! String) != nil)
        precondition(PalmSessionStore.sessions[AuthService.shared.accountKey] != nil, "Request intent must be durable before sending")
        bodies.append(json)
        let action = onRequest; onRequest = nil; action?()
        precondition(!replies.isEmpty)
        return replies.removeFirst()
    }
}

@main enum PalmModelChecks {
    @MainActor static func main() async throws {
        let canonical = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
        var payload = try JSONSerialization.jsonObject(with: canonical) as! [String: Any]
        payload["account"] = ["questionsAvailable": 3]
        let complete = BackendClient.Response(status: 200, data: try JSONSerialization.data(withJSONObject: payload))
        let profile = UserProfile(name: "Asha", gender: "Woman", coreFocus: "Growth")
        let photo = PalmPhoto(jpeg: Data(count: 500), width: 300, height: 500)
        func response(_ status: Int, code: String = "") -> BackendClient.Response {
            BackendClient.Response(status: status, data: try! JSONSerialization.data(withJSONObject: ["code": code, "account": [:]]))
        }
        func fresh() -> PalmModel {
            AuthService.shared.accountKey = "reader"; AuthService.shared.isSignedIn = true
            PalmSessionStore.sessions = [:]; PalmSessionStore.failSave = false
            BackendClient.replies = []; BackendClient.bodies = []; BackendClient.onRequest = nil
            AccountState.shared.applications = 0
            let m = PalmModel(); m.restore(); return m
        }
        func finish(_ m: PalmModel) async {
            for _ in 0..<1000 { if !m.isLoading { return }; await Task.yield() }
            preconditionFailure("Reading did not complete")
        }

        let empty = fresh()
        empty.begin(profile: profile)
        precondition(BackendClient.bodies.isEmpty)
        empty.usePhoto(photo)
        AuthService.shared.isSignedIn = false
        empty.begin(profile: profile)
        precondition(empty.notice?.kind == .signIn && BackendClient.bodies.isEmpty)

        let cannotSave = fresh(); cannotSave.usePhoto(photo)
        PalmSessionStore.failSave = true
        cannotSave.begin(profile: profile)
        precondition(BackendClient.bodies.isEmpty && cannotSave.session == nil)

        let m = fresh(); m.usePhoto(photo)
        BackendClient.replies = [nil]
        m.begin(profile: profile); m.begin(profile: profile)
        await finish(m)
        precondition(BackendClient.bodies.count == 1 && m.reading == nil && m.notice?.kind == .retry)
        let firstBody = BackendClient.bodies[0]
        let restored = PalmModel(); restored.restore()
        precondition(restored.session?.requestID == firstBody["requestId"] as? String && restored.photo == photo)
        precondition(BackendClient.bodies.count == 1, "Restore must not submit a paid reading")
        BackendClient.replies = [complete]
        restored.retry(); restored.retry()
        await finish(restored)
        precondition(restored.reading?.isValidPalm == true && AccountState.shared.applications == 1)
        precondition(BackendClient.bodies.count == 2)
        precondition(NSDictionary(dictionary: firstBody).isEqual(to: BackendClient.bodies[1]))
        let reopened = PalmModel(); reopened.restore()
        precondition(reopened.reading == restored.reading && BackendClient.bodies.count == 2)
        reopened.startOver()
        precondition(reopened.photo == nil && reopened.reading == nil && PalmSessionStore.sessions.isEmpty)

        for (status, code, kind) in [(401, "", PalmModel.NoticeKind.signIn), (402, "", .allowance), (403, "", .pro),
                                      (400, "", .rejected), (409, "", .retry), (429, "pro_daily_cap", .allowance), (429, "", .retry), (503, "", .retry)] {
            let value = fresh(); value.usePhoto(photo); BackendClient.replies = [response(status, code: code)]
            value.begin(profile: profile); await finish(value)
            precondition(value.notice?.kind == kind && value.reading == nil && value.session != nil)
        }

        let malformed = fresh(); malformed.usePhoto(photo)
        BackendClient.replies = [BackendClient.Response(status: 200, data: Data("{}".utf8))]
        malformed.begin(profile: profile); await finish(malformed)
        precondition(malformed.reading == nil && malformed.notice?.kind == .retry)

        let invalid = fresh(); invalid.usePhoto(photo)
        payload["isValidPalm"] = false
        BackendClient.replies = [BackendClient.Response(status: 200, data: try JSONSerialization.data(withJSONObject: payload))]
        invalid.begin(profile: profile); await finish(invalid)
        precondition(invalid.reading?.isValidPalm == false)

        let stale = fresh(); stale.usePhoto(photo); BackendClient.replies = [complete]
        BackendClient.onRequest = { AuthService.shared.accountKey = "another-reader" }
        stale.begin(profile: profile); await finish(stale)
        precondition(stale.reading == nil && AccountState.shared.applications == 0)
        precondition(!stale.isForCurrentAccount)
        stale.restore()
        precondition(stale.photo == nil && stale.session == nil)

        let beforeSend = fresh(); beforeSend.usePhoto(photo)
        beforeSend.begin(profile: profile)
        AuthService.shared.accountKey = "changed-before-send"
        await finish(beforeSend)
        precondition(BackendClient.bodies.isEmpty && beforeSend.reading == nil)

        let cancelled = fresh(); cancelled.usePhoto(photo); BackendClient.replies = [complete]
        BackendClient.onRequest = { cancelled.cancel() }
        cancelled.begin(profile: profile); await finish(cancelled)
        precondition(cancelled.reading == nil && AccountState.shared.applications == 0)
        precondition(PalmSessionStore.sessions["reader"] != nil)
        print("Palm model checks passed: explicit submission, durable intent, identical retry, no automatic resume, cached result, gates, failures, cancellation and account isolation.")
    }
}
