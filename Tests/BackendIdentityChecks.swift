import Foundation

@MainActor final class AuthService {
    static let shared = AuthService()
    var accountKey = "reader"
    var isSignedIn = true
    var user: String? = "signed-in"
    var tokenAction: (() -> Void)?
    var refreshAction: (() -> Void)?
    func idToken() async -> String? { tokenAction?(); tokenAction = nil; await Task.yield(); return "fake-token" }
    func forceRefresh() async -> Bool { refreshAction?(); return true }
}
@MainActor enum BackendConfig { static let url = URL(string: "https://orbitara-unit-test.invalid/") }
// The production adapter uses Firebase App Check; this host fixture must never contact it.
@MainActor enum AppCheckSetup {
    static var tokenAction: (() -> Void)?
    static func token() async -> String? {
        tokenAction?(); tokenAction = nil
        await Task.yield()
        return "fake-app-check"
    }
    static func limitedUseToken() async -> String? { "fake-limited-app-check" }
}

final class RequestRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var requests: [URLRequest] = []
    private var status = 200
    private var body = Data()
    func reset(status: Int = 200, body: String = "{\"success\":true,\"authDeleted\":true}") {
        lock.lock(); defer { lock.unlock() }; requests = []; self.status = status; self.body = Data(body.utf8)
    }
    func record(_ request: URLRequest) -> (Int, Data) {
        lock.lock(); defer { lock.unlock() }; requests.append(request); return (status, body)
    }
    var count: Int { lock.lock(); defer { lock.unlock() }; return requests.count }
}

final class StubProtocol: URLProtocol, @unchecked Sendable {
    static let recorder = RequestRecorder()
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "orbitara-unit-test.invalid" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let (status, body) = Self.recorder.record(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@main enum BackendIdentityChecks {
    @MainActor static func main() async {
        precondition(URLProtocol.registerClass(StubProtocol.self))
        defer { URLProtocol.unregisterClass(StubProtocol.self) }
        let auth = AuthService.shared
        var measurements: [BackendClient.Measurement] = []
        BackendClient.measure = { measurements.append($0) }
        defer { BackendClient.measure = { _ in } }
        let recorder = StubProtocol.recorder
        recorder.reset()
        let success = await BackendClient.send("palmistry", method: "POST", json: [:], expectedAccount: "reader")
        precondition(success?.status == 200 && recorder.count == 1)
        precondition(measurements.count == 1 && measurements[0].owner == "reader" && measurements[0].path == "palmistry" && measurements[0].status == 200)
        recorder.reset()
        let telemetry = await BackendClient.send("events", method: "POST", json: [:], expectedAccount: "reader")
        precondition(telemetry?.status == 200 && measurements.count == 1, "Telemetry requests must not recursively measure themselves")

        recorder.reset()
        auth.accountKey = "another-reader"
        let before = await BackendClient.send("palmistry", method: "POST", json: [:], expectedAccount: "reader")
        precondition(before == nil && recorder.count == 0)

        auth.accountKey = "reader"
        auth.tokenAction = { auth.accountKey = "another-reader" }
        let during = await BackendClient.send("palmistry", method: "POST", json: [:], expectedAccount: "reader")
        precondition(during == nil && recorder.count == 0)
        precondition(measurements.count == 1, "A rejected account must not emit request metrics")

        auth.accountKey = "reader"
        AppCheckSetup.tokenAction = { auth.accountKey = "another-reader" }
        let duringAppCheck = await BackendClient.send("palmistry", method: "POST", json: [:], expectedAccount: "reader")
        precondition(duringAppCheck == nil && recorder.count == 0,
                     "App Check suspension must not upload an old reader's body under a new account")

        recorder.reset(status: 401)
        auth.accountKey = "reader"
        auth.refreshAction = { auth.accountKey = "another-reader" }
        let refresh = await BackendClient.send("palmistry", method: "POST", json: [:], expectedAccount: "reader")
        precondition(refresh == nil && recorder.count == 1, "A 401 must not replay the photo under a new account")
        recorder.reset(); auth.accountKey = "reader"
        let deleted = await BackendClient.deleteAccountData(expectedAccount: "reader")
        precondition(deleted == .accountErased && recorder.count == 1)
        recorder.reset(); auth.tokenAction = { auth.accountKey = "another-reader" }
        let changed = await BackendClient.deleteAccountData(expectedAccount: "reader")
        precondition(changed == nil && recorder.count == 0, "Account deletion must never borrow the next reader's token")
        auth.accountKey = "reader"
        recorder.reset(body: "{\"success\":true}")
        let legacy = await BackendClient.deleteAccountData(expectedAccount: "reader")
        precondition(legacy == .dataErased)
        for body in ["{}", "{\"success\":false,\"authDeleted\":true}", "broken"] {
            recorder.reset(body: body)
            let invalid = await BackendClient.deleteAccountData(expectedAccount: "reader")
            precondition(invalid == nil, "An unconfirmed deletion cannot erase local files")
        }
        print("Backend identity checks passed: matching account, pre-send switch, token/App Check lookup switches and 401 refresh switch. All HTTP was intercepted locally.")
    }
}
