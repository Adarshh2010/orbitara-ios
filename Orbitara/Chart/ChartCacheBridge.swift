import Foundation
import OrbitaraCore

/// Only the free explorer's snapshots live here. Paid reports keep their own calculation basis.
enum ChartCacheBridge {
    static let shared: ChartCache = {
        let directory = URL.cachesDirectory.appendingPathComponent("OrbitaraBirthCharts", isDirectory: true)
        let revision: String? = Bundle.main.url(forResource: "core_content_revision", withExtension: "txt")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines) }
            .flatMap { $0.count == 64 && $0.allSatisfy(\.isHexDigit) ? $0 : nil }
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        let platform = ProcessInfo.processInfo.operatingSystemVersionString
        return ChartCache(account: { AuthService.shared.accountKey }, storage: ChartCacheStorage(directory: directory), key: { input in
            guard let revision, let bytes = try? JSONEncoder().encode(input), let text = String(data: bytes, encoding: .utf8),
                  let identity = NatalCachePolicy.shared.identityJson(input: text, revision: "explorer-v1|\(revision)|\(version)|\(build)|\(platform)") else { return nil }
            return ChartCacheStorage.digest(Data(identity.utf8))
        }, validate: { input, chart in
            guard let bytes = try? JSONEncoder().encode(input), let text = String(data: bytes, encoding: .utf8),
                  let raw = try? JSONEncoder().encode(chart), let snapshot = String(data: raw, encoding: .utf8) else { return false }
            return NatalCachePolicy.shared.reusable(input: text, snapshot: snapshot)
        }, calculate: { input in
            await Task.detached(priority: .userInitiated) { ChartSnapshotBridge.calculate(input) }.value
        })
    }()
}
