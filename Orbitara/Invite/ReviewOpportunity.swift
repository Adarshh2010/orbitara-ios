import Foundation

struct ReviewOpportunity: Equatable {
    let id = UUID()
    let owner: String
    let trigger: String
}

enum ReviewListing {
    static func url(_ raw: String?) -> URL? {
        guard let raw, var parts = URLComponents(string: raw), parts.scheme == "https", parts.host == "apps.apple.com",
              parts.user == nil, parts.password == nil, parts.port == nil,
              let id = parts.path.split(separator: "/").last, id.hasPrefix("id"),
              !id.dropFirst(2).isEmpty, id.dropFirst(2).allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        parts.queryItems = [URLQueryItem(name: "action", value: "write-review")]
        parts.fragment = nil
        return parts.url
    }
}
