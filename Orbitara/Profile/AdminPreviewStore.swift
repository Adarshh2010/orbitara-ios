import Foundation
import Observation

nonisolated struct AdminPreview: Equatable {
    var pro = false
    var natal = false
    var forecast = false
    var reports = 0
    var questions = 0
    var streak = 1
}

/// Account-bound, memory-only presentation values. Never written to receipts, backups or quota.
@MainActor @Observable final class AdminPreviewStore {
    static let shared = AdminPreviewStore(account: { AuthService.shared.accountKey }, allowed: { AdminAccess.allowed })
    @ObservationIgnored private let account: () -> String
    @ObservationIgnored private let allowed: () -> Bool
    private var owner = ""
    private var preview: AdminPreview?
    init(account: @escaping () -> String, allowed: @escaping () -> Bool) { self.account = account; self.allowed = allowed }
    var value: AdminPreview? { allowed() && owner == account() ? preview : nil }
    var isActive: Bool { value != nil }
    @discardableResult func set(_ value: AdminPreview) -> Bool {
        guard allowed() else { reset(); return false }
        var safe = value
        safe.reports = min(max(safe.reports, 0), 10_000)
        safe.questions = min(max(safe.questions, 0), 1_000_000)
        safe.streak = min(max(safe.streak, 1), 3650)
        owner = account(); preview = safe
        return true
    }
    func reset() { preview = nil; owner = "" }
}

/// Views read this presentation layer; payment services and sync continue to read AccountState.
@MainActor final class AccountPresentation {
    static let shared = AccountPresentation()
    private let live: AccountState
    private let previews: AdminPreviewStore
    convenience init() { self.init(live: .shared, previews: .shared) }
    init(live: AccountState, previews: AdminPreviewStore) { self.live = live; self.previews = previews }
    var isPremium: Bool { previews.value?.pro ?? live.isPremium }
    var serverPremium: Bool { live.serverPremium }
    var natalChartUnlocked: Bool { previews.value?.natal ?? live.natalChartUnlocked }
    var forecast2027Unlocked: Bool { previews.value?.forecast ?? live.forecast2027Unlocked }
    var questionsAvailable: Int? { previews.value?.questions ?? live.questionsAvailable }
    var walletQuestions: Int? { previews.value?.questions ?? live.walletQuestions }
    var dailyQuestionsCap: Int? { previews.isActive ? nil : live.dailyQuestionsCap }
    var dailyQuestionsRemaining: Int? { previews.isActive ? nil : live.dailyQuestionsRemaining }
    var compatibilityReportsAvailable: Int? { previews.value?.reports ?? live.compatibilityReportsAvailable }
    var compatibilityReportsGranted: Int? { previews.value?.reports ?? live.compatibilityReportsGranted }
    var referralBonusesPaid: Int? { live.referralBonusesPaid }
    @discardableResult func refresh() async -> Bool { await live.refresh() }
    @discardableResult func syncPurchases() async -> Bool { await live.syncPurchases() }
    func reset(for account: String) { live.reset(for: account) }
}

@MainActor enum StreakPresentation {
    static var current: Int { AdminPreviewStore.shared.value?.streak ?? StreakStore.shared.current }
    static var longest: Int { max(current, StreakStore.shared.longest) }
}
