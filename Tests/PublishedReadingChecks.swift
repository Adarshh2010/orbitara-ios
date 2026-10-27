import Foundation

final class HistoryReplyBox: @unchecked Sendable {
    private let lock = NSLock()
    private var status = 200
    private var body = Data()
    private var requests: [URLRequest] = []
    func set(_ status: Int, body: Data) { lock.lock(); defer { lock.unlock() }; self.status = status; self.body = body; requests = [] }
    func next(_ request: URLRequest) -> (Int, Data) { lock.lock(); defer { lock.unlock() }; requests.append(request); return (status, body) }
    var all: [URLRequest] { lock.lock(); defer { lock.unlock() }; return requests }
}
final class HistoryURLProtocol: URLProtocol, @unchecked Sendable {
    static let replies = HistoryReplyBox()
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let (status, data) = Self.replies.next(request)
        if status == -1 { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)); return }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@main enum PublishedReadingChecks {
    static func expect(_ value: Bool, _ message: String = "Published reading check failed") { precondition(value, message) }
    @MainActor static func main() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [HistoryURLProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let service = PublishedReadingService(base: URL(string: "https://reading-check.invalid/api"), session: session,
            token: "fake-token", clientID: "reader-test")
        let body = Data("{\"headline\":\"That morning\",\"text\":\"The words from that day.\",\"archived\":true}".utf8)
        HistoryURLProtocol.replies.set(200, body: body)
        let result = await service.fetch(sign: "Taurus", date: "2026-10-23")
        expect(result?.headline == "That morning" && result?.text == "The words from that day.")
        let request = HistoryURLProtocol.replies.all.single
        expect(request.url?.path == "/api/horoscope/published" && request.httpMethod == "GET")
        let query = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!.queryItems!
        expect(query.contains(.init(name: "sign", value: "taurus")) && query.contains(.init(name: "date", value: "2026-10-23")))
        expect(request.httpBody == nil && request.timeoutInterval == 15)
        expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer fake-token")
        expect(request.value(forHTTPHeaderField: "x-client-id") == "reader-test")
        expect(request.value(forHTTPHeaderField: "x-timezone-offset") != nil)
        for status in [404, 401, 503, -1] {
            HistoryURLProtocol.replies.set(status, body: body)
            expect(await service.fetch(sign: "Taurus", date: "2026-10-23") == nil)
            expect(HistoryURLProtocol.replies.all.count == 1, "Missing/offline must never fall back to the generating route")
            expect(HistoryURLProtocol.replies.all[0].url?.path == "/api/horoscope/published")
        }
        for data in [Data("{}".utf8), Data("broken".utf8), Data("{\"headline\":\"No words\",\"text\":\"  \"}".utf8), Data(repeating: 65, count: 262_145)] {
            HistoryURLProtocol.replies.set(200, body: data)
            expect(await service.fetch(sign: "Taurus", date: "2026-10-23") == nil)
        }
        let unconfigured = PublishedReadingService(base: nil, session: session)
        let before = HistoryURLProtocol.replies.all.count
        expect(await unconfigured.fetch(sign: "Taurus", date: "2026-10-23") == nil)
        expect(HistoryURLProtocol.replies.all.count == before)

        let date = ISO8601DateFormatter().date(from: "2026-01-01T00:30:00Z")!
        expect(DailyHoroscopeService.dateKey(date, zone: TimeZone(identifier: "America/Los_Angeles")!) == "2025-12-31")
        expect(DailyHoroscopeService.dateKey(date, zone: TimeZone(identifier: "Asia/Kolkata")!) == "2026-01-01")
        let leap = ISO8601DateFormatter().date(from: "2024-03-01T00:30:00Z")!
        expect(DailyHoroscopeService.dateKey(leap, zone: TimeZone(identifier: "America/New_York")!) == "2024-02-29")
        print("Published HTTP checks passed: read-only route, query/date boundaries, missing/offline/no fallback, payload validation and Gregorian time-zone keys. HTTP was intercepted locally.")
    }
}

private extension Array {
    var single: Element { precondition(count == 1); return self[0] }
}
