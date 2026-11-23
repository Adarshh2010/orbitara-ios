import Foundation

@MainActor final class AuthService {
    static let shared = AuthService()
    var published = ProfileIdentity(key: "reader", isGuest: false)
    var sdk: ProfileIdentity? = .init(key: "reader", isGuest: false)
    var epoch = UUID()
    var authenticating = false
    var tokenAction: (() -> Void)?
    var refreshAction: (() -> Void)?
    var tokenResults: [String?] = []
    var authorizations = 0
    var fetches = 0
    var refreshes = 0
    var accountKey: String {
        get { published.key }
        set { published = .init(key: newValue, isGuest: false); sdk = published; epoch = UUID() }
    }
    private var current: AuthSessionProof? {
        guard !authenticating, let sdk, sdk == published else { return nil }
        return .init(identity: published, lease: .init(owner: published.key, epoch: epoch))
    }
    private var storedIssuer: AuthTokenIssuer?
    private var issuer: AuthTokenIssuer {
        if let storedIssuer { return storedIssuer }
        let issuer = AuthTokenIssuer(current: { [self] in current }, fetch: { [self] _, force in
        fetches += 1
        if force { refreshes += 1; let action = refreshAction; refreshAction = nil; action?() }
        else { let action = tokenAction; tokenAction = nil; action?() }
        await Task.yield()
        if !tokenResults.isEmpty { return tokenResults.removeFirst() }
        return sdk.map { "fake-token-for-\($0.key)" }
        }, pause: { await Task.yield() })
        storedIssuer = issuer
        return issuer
    }
    var canReadPublicConfiguration: Bool { !Task.isCancelled && sdk == nil && published == .local && !authenticating }
    func configurationAuthorization() async -> AppConfigurationAuthorization {
        if canReadPublicConfiguration { return .publicRead }
        guard let current, let receipt = await issuer.issue(current) else { return .unavailable }
        return .session(receipt)
    }
    func reset() {
        published = .init(key: "reader", isGuest: false); sdk = published; epoch = UUID(); authenticating = false
        tokenAction = nil; refreshAction = nil; tokenResults = []; authorizations = 0; fetches = 0; refreshes = 0
    }
    func authorizeBackend(expectedAccount: String? = nil) async -> AuthTokenReceipt? {
        authorizations += 1
        guard let current, expectedAccount == nil || (current.identity.key == expectedAccount && !current.identity.isGuest) else { return nil }
        return await issuer.issue(current)
    }
    func refreshBackendSession(_ proof: AuthSessionProof) async -> AuthTokenReceipt? { await issuer.issue(proof, force: true) }
    func isCurrentBackendSession(_ proof: AuthSessionProof) -> Bool { issuer.isCurrent(proof) }
    func canReceiveAccountErasure(_ proof: AuthSessionProof) -> Bool { sdk == nil && (published == .local || published == proof.identity) }
}
@MainActor enum BackendConfig { static let url = URL(string: "https://orbitara-unit-test.invalid/") }
@MainActor enum ClientID { static let installation = "fixture-installation" }
@MainActor enum AppCheckSetup {
    static var tokenAction: (() -> Void)?
    static var limitedAction: (() -> Void)?
    static func token() async -> String? {
        let action = tokenAction; tokenAction = nil; action?(); await Task.yield(); return "fake-app-check"
    }
    static func limitedUseToken() async -> String? {
        let action = limitedAction; limitedAction = nil; action?(); await Task.yield(); return "fake-limited-app-check"
    }
}

final class RequestRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var requests: [URLRequest] = []
    private var statuses = [200]
    private var body = Data()
    private var beforeReply: (@MainActor @Sendable () -> Void)?
    func reset(statuses: [Int] = [200], body: String = "{\"success\":true,\"authDeleted\":true}", beforeReply: (@MainActor @Sendable () -> Void)? = nil) {
        lock.lock(); defer { lock.unlock() }
        requests = []; self.statuses = statuses; self.body = Data(body.utf8); self.beforeReply = beforeReply
    }
    func record(_ request: URLRequest) -> (Int, Data, (@MainActor @Sendable () -> Void)?) {
        lock.lock(); defer { lock.unlock() }
        requests.append(request)
        let status = statuses.count > 1 ? statuses.removeFirst() : statuses[0]
        let action = beforeReply; beforeReply = nil
        return (status, body, action)
    }
    var all: [URLRequest] { lock.lock(); defer { lock.unlock() }; return requests }
    var count: Int { all.count }
}
final class StubProtocol: URLProtocol, @unchecked Sendable {
    static let recorder = RequestRecorder()
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "orbitara-unit-test.invalid" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        var captured = request
        if captured.httpBody == nil, let stream = captured.httpBodyStream {
            stream.open(); defer { stream.close() }
            var bytes = Data(), buffer = [UInt8](repeating: 0, count: 4096)
            while true {
                let count = stream.read(&buffer, maxLength: buffer.count)
                precondition(count >= 0)
                if count == 0 { break }
                bytes.append(contentsOf: buffer.prefix(count))
                precondition(bytes.count <= 65_536, "Fixture body is unexpectedly large")
            }
            captured.httpBody = bytes
        }
        let (status, body, action) = Self.recorder.record(captured)
        Task { @MainActor in
            action?()
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() {}
}

@main enum BackendIdentityChecks {
    static func expect(_ condition: Bool, _ message: String = "Backend identity check failed") { precondition(condition, message) }
    @MainActor static func main() async {
        expect(URLProtocol.registerClass(StubProtocol.self))
        defer { URLProtocol.unregisterClass(StubProtocol.self) }
        let auth = AuthService.shared, recorder = StubProtocol.recorder
        var measurements: [BackendClient.Measurement] = []
        BackendClient.measure = { measurements.append($0) }
        defer { BackendClient.measure = { _ in } }
        func fresh() {
            auth.reset(); recorder.reset(); measurements = []
            AppCheckSetup.tokenAction = nil; AppCheckSetup.limitedAction = nil
        }
        func send(_ expected: String? = "reader") async -> BackendClient.Response? {
            await BackendClient.send("ask", method: "POST", json: ["fixtureOwner": "reader"], expectedAccount: expected)
        }
        fresh()
        let success = await send()
        expect(success?.status == 200 && recorder.count == 1)
        let request = recorder.all[0]
        expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer fake-token-for-reader")
        expect(request.value(forHTTPHeaderField: "x-client-id") == "reader")
        expect(request.value(forHTTPHeaderField: "X-Firebase-AppCheck") == "fake-app-check")
        expect(request.value(forHTTPHeaderField: "X-Firebase-AppCheck-Limited") == "fake-limited-app-check")
        expect(measurements.count == 1 && measurements[0].owner == "reader")
        _ = await BackendClient.send("events", method: "POST", json: [:], expectedAccount: "reader")
        expect(measurements.count == 1, "Telemetry cannot recursively measure itself")

        fresh(); auth.accountKey = "another-reader"
        expect(await send() == nil && recorder.count == 0)
        fresh(); auth.sdk = .init(key: "different-sdk-reader", isGuest: false)
        expect(await send() == nil && recorder.count == 0 && auth.fetches == 0, "An SDK/publication mismatch must not borrow a token")
        fresh(); auth.sdk = .init(key: "reader", isGuest: true)
        expect(await send() == nil && recorder.count == 0, "UID equality alone does not prove the same Auth role")
        fresh(); auth.authenticating = true
        expect(await send() == nil && recorder.count == 0)

        fresh(); auth.tokenAction = { auth.sdk = .init(key: "different-sdk-reader", isGuest: false) }
        expect(await send() == nil && recorder.count == 0 && measurements.isEmpty)
        fresh(); auth.tokenAction = { auth.accountKey = "other"; auth.accountKey = "reader" }
        expect(await send() == nil && recorder.count == 0, "A/B/A cannot reuse an old token proof")
        fresh(); AppCheckSetup.tokenAction = { auth.sdk = .init(key: "different-sdk-reader", isGuest: false) }
        expect(await send() == nil && recorder.count == 0)
        fresh(); AppCheckSetup.limitedAction = { auth.sdk = .init(key: "different-sdk-reader", isGuest: false) }
        expect(await send() == nil && recorder.count == 0)
        fresh(); auth.tokenResults = [nil, nil]
        expect(await send() == nil && recorder.count == 0 && auth.refreshes == 1, "Private calls require an actual nonempty token")
        fresh(); auth.tokenResults = ["", ""]
        expect(await send() == nil && recorder.count == 0)
        fresh(); auth.tokenAction = { withUnsafeCurrentTask { $0?.cancel() } }
        let canceled = Task { await send() }
        expect(await canceled.value == nil && recorder.count == 0)

        fresh(); recorder.reset(statuses: [401, 200]); auth.tokenResults = ["cached", "refreshed"]
        expect(await send()?.status == 200 && recorder.count == 2 && auth.refreshes == 1)
        expect(recorder.all[0].httpBody?.isEmpty == false && recorder.all[0].httpBody == recorder.all[1].httpBody)
        expect(recorder.all[0].value(forHTTPHeaderField: "Authorization") == "Bearer cached")
        expect(recorder.all[1].value(forHTTPHeaderField: "Authorization") == "Bearer refreshed")
        expect(recorder.all.allSatisfy { $0.value(forHTTPHeaderField: "x-client-id") == "reader" })
        fresh(); recorder.reset(statuses: [401]); auth.refreshAction = { auth.sdk = .init(key: "different-sdk-reader", isGuest: false) }
        expect(await send() == nil && recorder.count == 1)
        fresh()
        var offerCurrent = true
        AppCheckSetup.tokenAction = { offerCurrent = false }
        expect(await BackendClient.send("streak/restore", method: "POST", json: ["streakDays": 12],
            expectedAccount: "reader", shouldSend: { offerCurrent }) == nil && recorder.count == 0)
        fresh()
        offerCurrent = true
        recorder.reset(statuses: [401], beforeReply: { offerCurrent = false })
        expect(await BackendClient.send("streak/restore", method: "POST", json: ["streakDays": 12],
            expectedAccount: "reader", shouldSend: { offerCurrent }) == nil && recorder.count == 1 && auth.refreshes == 0)
        fresh(); recorder.reset(beforeReply: { auth.sdk = .init(key: "different-sdk-reader", isGuest: false) })
        expect(await send() == nil && recorder.count == 1 && measurements.isEmpty, "A late response cannot be retagged for the new SDK account")
        fresh(); recorder.reset(beforeReply: { auth.accountKey = "other"; auth.accountKey = "reader" })
        expect(await send() == nil && recorder.count == 1)
        fresh()
        expect(await BackendClient.send("ask", method: "POST", json: ["invalid": Double.nan], expectedAccount: "reader") == nil && recorder.count == 0 && auth.authorizations == 0)

        fresh(); auth.sdk = nil; auth.published = .local
        let config = await BackendClient.appConfiguration()
        expect(config?.status == 200 && recorder.count == 1 && auth.authorizations == 0 && auth.fetches == 0)
        expect(recorder.all[0].value(forHTTPHeaderField: "Authorization") == nil)
        expect(recorder.all[0].value(forHTTPHeaderField: "x-client-id") == "fixture-installation")
        expect(recorder.all[0].value(forHTTPHeaderField: "X-Firebase-AppCheck") == "fake-app-check")

        fresh()
        expect(await BackendClient.appConfiguration()?.status == 200 && recorder.count == 1 && auth.fetches == 1)
        expect(recorder.all[0].value(forHTTPHeaderField: "Authorization") == "Bearer fake-token-for-reader")
        expect(recorder.all[0].value(forHTTPHeaderField: "x-client-id") == "reader", "Existing users retain UID-targeted flags/variants")
        fresh(); auth.sdk = .init(key: "different-sdk-reader", isGuest: false)
        expect(await BackendClient.appConfiguration() == nil && recorder.count == 0)
        fresh(); auth.tokenResults = [nil, nil]
        expect(await BackendClient.appConfiguration() == nil && recorder.count == 0, "A token failure must not silently replace targeted config with public defaults")
        fresh(); auth.sdk = nil; auth.published = .local
        AppCheckSetup.tokenAction = { auth.sdk = .init(key: "reader", isGuest: false) }
        expect(await BackendClient.appConfiguration() == nil && recorder.count == 0)
        fresh(); auth.published = .init(key: "fixture-guest", isGuest: true); auth.sdk = auth.published
        expect(await BackendClient.send("streak/checkin", method: "POST", json: ["currentStreak": 1])?.status == 200)
        expect(recorder.all[0].value(forHTTPHeaderField: "x-client-id") == "fixture-guest")
        expect(recorder.all[0].value(forHTTPHeaderField: "Authorization") == "Bearer fake-token-for-fixture-guest")

        fresh()
        expect(await BackendClient.deleteAccountData(expectedAccount: "reader") == .accountErased)
        fresh(); recorder.reset(beforeReply: { auth.sdk = nil })
        expect(await BackendClient.deleteAccountData(expectedAccount: "reader") == .accountErased, "Confirmed server Auth removal may precede its response")
        fresh(); recorder.reset(beforeReply: { auth.sdk = nil; auth.published = .local; auth.epoch = UUID() })
        expect(await BackendClient.deleteAccountData(expectedAccount: "reader") == .accountErased)
        fresh(); recorder.reset(beforeReply: { auth.accountKey = "other" })
        expect(await BackendClient.deleteAccountData(expectedAccount: "reader") == nil)
        fresh(); recorder.reset(body: "{\"success\":true}", beforeReply: { auth.sdk = nil })
        expect(await BackendClient.deleteAccountData(expectedAccount: "reader") == nil, "SDK disappearance without a confirmed Auth erasure cannot clear local data")
        fresh(); recorder.reset(body: "{\"success\":true}")
        expect(await BackendClient.deleteAccountData(expectedAccount: "reader") == .dataErased)
        for body in ["{}", "{\"success\":false,\"authDeleted\":true}", "broken"] {
            fresh(); recorder.reset(body: body)
            expect(await BackendClient.deleteAccountData(expectedAccount: "reader") == nil)
        }
        print("Backend identity checks passed: separate SDK/app identities, role/epoch proofs, token/App Check/limited-token races, frozen 401 retries, late-response isolation, cancellation, malformed bodies, public configuration without Auth and typed erasure-after-sign-out. Production issuer/sender with fake SDK and intercepted HTTP only.")
    }
}
