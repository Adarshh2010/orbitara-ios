import Foundation
import OrbitaraCore

extension RemoteConfigStore {
    static let shared = RemoteConfigStore(defaults: .standard,
        account: { AuthService.shared.accountKey },
        fetch: {
            guard let response = await BackendClient.send("app-config", timeout: 20), response.status == 200 else { return nil }
            return response.data
        }, decode: RemoteConfigBridge.parse)
}

enum RemoteConfigBridge {
    static func parse(_ data: Data) -> RemoteConfigSnapshot? {
        guard data.count <= 262_144, let raw = String(data: data, encoding: .utf8),
              let parsed = AppConfig.companion.parse(raw: raw) else { return nil }
        let a = parsed.announcement.map {
            RemoteConfigSnapshot.Announcement(id: $0.id, title: $0.title, body: $0.body, link: $0.link, level: $0.level)
        }
        return RemoteConfigSnapshot(flags: parsed.flags.mapValues { $0.boolValue },
            maintenance: parsed.maintenanceEnabled, maintenanceMessage: parsed.maintenanceMessage,
            announcement: a, androidMinVersionCode: Int(parsed.minSupportedVersionCode),
            supportEmail: parsed.supportEmailOrDefault, privacyURL: parsed.privacyUrl, termsURL: parsed.termsUrl)
    }
}
