import Foundation

/// Shadows Foundation only in this isolated host executable. It never opens real preferences.
final class UserDefaults {
    static let standard = UserDefaults()
    var reads = 0
    private let values: [String: Any] = [
        "orbitaraStep": "notifications", "orbitaraAboutStage": 2, "orbitaraHome": true,
        "orbitaraScrollTo": "questions", "orbitaraTab": "profile", "orbitaraPage": "wallet",
        "orbitaraAskDemo": "ex", "orbitaraChart": "vedic", "orbitaraTarot": "three",
        "orbitaraLive": true, "orbitaraDark": false
    ]
    func string(forKey key: String) -> String? { reads += 1; return values[key] as? String }
    func integer(forKey key: String) -> Int { reads += 1; return values[key] as? Int ?? 0 }
    func bool(forKey key: String) -> Bool { reads += 1; return values[key] as? Bool ?? false }
    func object(forKey key: String) -> Any? { reads += 1; return values[key] }
}
enum OnboardingFlow {
    enum Step: Int, CaseIterable, Comparable {
        case welcome, birthday, birthTime, birthPlace, focus, skyAssembly, signup, offer, lifeRating, notifications
        nonisolated static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    }
}

@main enum ReleaseLaunchChecks {
    static func main() {
        #if DEBUG
        precondition(DebugLaunch.onboardingStep == .notifications && DebugLaunch.aboutStage == 2)
        precondition(DebugLaunch.homeProfile?.name == "Asha" && DebugLaunch.homeProfile?.latitude != nil)
        precondition(DebugLaunch.scrollTo == "questions" && DebugLaunch.tab == "profile" && DebugLaunch.page == "wallet")
        precondition(DebugLaunch.askDemo == "ex" && DebugLaunch.chartSystem == "vedic" && DebugLaunch.tarot == "three")
        precondition(DebugLaunch.live && DebugLaunch.dark == false && UserDefaults.standard.reads > 0)
        print("Debug launch positive control passed using hostile fixture switches and a preference spy.")
        #else
        precondition(DebugLaunch.onboardingStep == nil && DebugLaunch.aboutStage == 0 && DebugLaunch.homeProfile == nil)
        precondition(DebugLaunch.scrollTo == nil && DebugLaunch.tab == nil && DebugLaunch.page == nil)
        precondition(DebugLaunch.askDemo == nil && DebugLaunch.chartSystem == nil && DebugLaunch.tarot == nil)
        precondition(!DebugLaunch.live && DebugLaunch.dark == nil)
        precondition(DebugLaunch.sampleProfile(upTo: .notifications) == UserProfile())
        precondition(UserDefaults.standard.reads == 0, "Release evaluated a debug launch preference")
        print("Release launch checks passed: all production DebugLaunch switches are inert and no preferences were read. No real data or app launch was used.")
        #endif
    }
}
