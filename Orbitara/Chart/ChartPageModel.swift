import Foundation
import Observation

/// Slow chart calculations may finish after navigation, edits or logout. Only the latest owns UI.
@MainActor @Observable final class ChartPageModel {
    private(set) var snapshot: ChartSnapshot?
    private(set) var owner = ""
    private(set) var isLoading = false
    private(set) var failed = false
    private var requestedProfile: UserProfile?
    private var epoch = UUID()
    private let account: () -> String
    private let prepare: (UserProfile) async -> ChartSnapshot?

    init(account: @escaping () -> String, prepare: @escaping (UserProfile) async -> ChartSnapshot?) {
        self.account = account; self.prepare = prepare
    }

    func load(_ profile: UserProfile) async {
        let generation = UUID(), uid = account()
        epoch = generation; owner = uid; requestedProfile = profile; snapshot = nil; failed = false; isLoading = true
        defer { if epoch == generation { isLoading = false } }
        let result = await prepare(profile)
        guard epoch == generation, uid == account(), !Task.isCancelled else { return }
        snapshot = result; isLoading = false; failed = result == nil
    }

    func cancel() {
        epoch = UUID(); requestedProfile = nil; snapshot = nil; isLoading = false; failed = false
    }

    var isCurrent: Bool { owner == account() }
    func current(for profile: UserProfile) -> ChartSnapshot? {
        isCurrent && requestedProfile == profile ? snapshot : nil
    }
    func hasFailed(for profile: UserProfile) -> Bool { isCurrent && requestedProfile == profile && failed }
}

/// Android's first chart introduction is a device preference, not a paid unlock or account field.
@MainActor final class ChartIntroductionStore {
    static let shared = ChartIntroductionStore(defaults: .standard)
    private let defaults: UserDefaults
    private let key = "orbitara.natal.bigThreeSeen"
    init(defaults: UserDefaults) { self.defaults = defaults }
    var hasSeen: Bool { defaults.bool(forKey: key) }
    func markSeen() { defaults.set(true, forKey: key) }
}
