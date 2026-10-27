import Foundation

/// Value boundary around the shared Android config parser; safe to persist/test without UI.
struct RemoteConfigSnapshot: Equatable, Sendable {
    struct Announcement: Equatable, Sendable, Identifiable {
        let id: String
        let title: String
        let body: String
        let link: String?
        let level: String
        var isUrgent: Bool { ["warning", "critical"].contains(level.lowercased()) }
    }
    var flags: [String: Bool] = [:]
    var maintenance = false
    var maintenanceMessage: String?
    var announcement: Announcement?
    var androidMinVersionCode = 0
    var supportEmail = "support@myorbitara.app"
    var privacyURL: String?
    var termsURL: String?

    func isEnabled(_ key: String) -> Bool { flags[key] ?? true }

    /// Only httpS web pages and the app's supported routes can be opened from remote copy.
    static func webURL(_ raw: String?) -> URL? {
        guard let raw, let url = URL(string: raw), url.scheme?.lowercased() == "https",
              url.host?.isEmpty == false, url.user == nil, url.password == nil else { return nil }
        return url
    }
}
