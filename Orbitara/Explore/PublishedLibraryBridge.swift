import Foundation
import OrbitaraCore

extension PublishedLibraryStore {
    static let shared = PublishedLibraryStore(cache: PublishedLibraryCache(file:
        URL.cachesDirectory.appendingPathComponent("OrbitaraEditorial", isDirectory: true).appendingPathComponent("published.json")),
        fetch: { await PublicLibraryService.fetch() }, apply: { PublishedLibraryBridge.apply($0) })
}

@MainActor enum PublishedLibraryBridge {
    private(set) static var editorialOrder: [String] = []

    static func apply(_ raw: String) -> LibraryFeedApplication {
        guard let pages = PublishedLibraryParser.shared.parse(raw: raw) else { return .invalid }
        let changed = Readables.shared.replaceEditorial(pages: pages)
        let editorial = Readables.shared.editorialIds()
        var seen = Set<String>()
        let order = pages.map(\.id).filter { editorial.contains($0) && seen.insert($0).inserted }
        if changed || order != editorialOrder {
            editorialOrder = order
            return .changed
        }
        return .unchanged
    }
}

/// Public, bounded GET. Does not call Auth/idToken or create an anonymous reader account.
enum PublicLibraryService {
    static func fetch() async -> String? {
        guard let base = BackendConfig.url,
              var components = URLComponents(url: base.appending(path: "content/published"), resolvingAgainstBaseURL: false) else { return nil }
        components.queryItems = [URLQueryItem(name: "type", value: "article"), URLQueryItem(name: "locale", value: "en")]
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token = await AppCheckSetup.token() { request.setValue(token, forHTTPHeaderField: "X-Firebase-AppCheck") }
        guard !Task.isCancelled else { return nil }
        request.setValue(ClientID.current, forHTTPHeaderField: "x-client-id")
        return await PublicLibraryTransport.fetch(request)
    }
}
