import Foundation

private final class ReplyBox: @unchecked Sendable {
    private let lock = NSLock()
    private var status = 200, length: Int?
    private var bytes = Data()
    private var received: [URLRequest] = []
    func set(_ status: Int, bytes: Data, length: Int? = nil) {
        lock.lock(); defer { lock.unlock() }
        self.status = status; self.bytes = bytes; self.length = length; received = []
    }
    func next(_ request: URLRequest) -> (Int, Data, Int?) {
        lock.lock(); defer { lock.unlock() }; received.append(request); return (status, bytes, length)
    }
    var requests: [URLRequest] { lock.lock(); defer { lock.unlock() }; return received }
}
private final class FeedProtocol: URLProtocol, @unchecked Sendable {
    static let box = ReplyBox()
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let (status, data, length) = Self.box.next(request)
        if status == -1 { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)); return }
        var headers = ["Content-Type": "application/json"]
        if let length { headers["Content-Length"] = String(length) }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@main enum PublicLibraryTransportChecks {
    static func expect(_ value: Bool) { precondition(value) }
    static func main() async {
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [FeedProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: URL(string: "https://library-check.invalid/content/published?type=article&locale=en")!, timeoutInterval: 20)
        request.setValue("fake-app-check", forHTTPHeaderField: "X-Firebase-AppCheck")
        request.setValue("fixture-install", forHTTPHeaderField: "x-client-id")
        let raw = "{\"items\":[]}"
        FeedProtocol.box.set(200, bytes: Data(raw.utf8))
        expect(await PublicLibraryTransport.fetch(request, session: session) == raw)
        let sent = FeedProtocol.box.requests[0]
        expect(sent.httpMethod == "GET" && sent.httpBody == nil && sent.value(forHTTPHeaderField: "Authorization") == nil)
        expect(sent.value(forHTTPHeaderField: "X-Firebase-AppCheck") == "fake-app-check" && sent.value(forHTTPHeaderField: "x-client-id") == "fixture-install")
        for status in [401, 404, 503, -1] {
            FeedProtocol.box.set(status, bytes: Data(raw.utf8))
            expect(await PublicLibraryTransport.fetch(request, session: session) == nil)
        }
        FeedProtocol.box.set(200, bytes: Data(raw.utf8), length: 1_048_577)
        expect(await PublicLibraryTransport.fetch(request, session: session) == nil)
        FeedProtocol.box.set(200, bytes: Data(repeating: 65, count: 1_048_577))
        expect(await PublicLibraryTransport.fetch(request, session: session) == nil)
        FeedProtocol.box.set(200, bytes: Data([0xff, 0xfe]))
        expect(await PublicLibraryTransport.fetch(request, session: session) == nil)
        print("Public library transport checks passed: production bounded stream, public GET/header preservation, status/offline errors, excessive declared/actual body and invalid UTF-8. URLProtocol interception only; no real account or network operation.")
    }
}
