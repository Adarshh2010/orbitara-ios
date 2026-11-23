import Foundation

/// Launch switches for checking screens in the Simulator, debug builds only. Passed as launch
/// arguments, e.g. `xcrun simctl launch <device> com.orbitara.astrology -orbitaraStep birthTime
/// -orbitaraDark YES`. Arguments are never stored, so they leave the app's own data untouched.
enum DebugLaunch {
    #if DEBUG
    /// The onboarding step to open on, with a sample reader filled in up to that step.
    static var onboardingStep: OnboardingFlow.Step? {
        guard let name = UserDefaults.standard.string(forKey: "orbitaraStep") else { return nil }
        return OnboardingFlow.Step.allCases.first { String(describing: $0) == name }
    }

    /// Which "About you" question to open on (0 name, 1 birthday, 2 which describes you).
    static var aboutStage: Int { UserDefaults.standard.integer(forKey: "orbitaraAboutStage") }

    /// Opens the main app with the sample reader (`-orbitaraHome YES`), skipping onboarding.
    static var homeProfile: UserProfile? {
        UserDefaults.standard.bool(forKey: "orbitaraHome") ? sampleProfile(upTo: .notifications) : nil
    }

    /// A section of Home to scroll to after launch (`-orbitaraScrollTo moon`).
    static var scrollTo: String? { UserDefaults.standard.string(forKey: "orbitaraScrollTo") }

    /// The main tab to open on (`-orbitaraTab ask`, `journal`, `explore` or `profile`).
    static var tab: String? { UserDefaults.standard.string(forKey: "orbitaraTab") }

    /// Opens an implemented page for simulator QA; ignored in release builds.
    static var page: String? { UserDefaults.standard.string(forKey: "orbitaraPage") }

    /// Shows a sample Ask conversation for store screenshots (`-orbitaraAskDemo ex`).
    static var askDemo: String? { UserDefaults.standard.string(forKey: "orbitaraAskDemo") }

    /// Opens the sample Sun reading dated 21 November with `-orbitaraReadingPreview YES`.
    static var readingPreviewDate: Date? {
        guard homeProfile != nil, UserDefaults.standard.bool(forKey: "orbitaraReadingPreview") else { return nil }
        return ISO8601DateFormatter().date(from: "2026-11-21T12:00:00Z")
    }

    /// Opens the birth chart in the Vedic kundali (`-orbitaraChart vedic`).
    static var chartSystem: String? { UserDefaults.standard.string(forKey: "orbitaraChart") }

    /// Opens a tarot reading straight away (`-orbitaraTarot daily` or `three`), for store captures.
    static var tarot: String? { UserDefaults.standard.string(forKey: "orbitaraTarot") }

    /// Plays demo states out in time instead of all at once (`-orbitaraLive YES`), for recordings.
    static var live: Bool { UserDefaults.standard.bool(forKey: "orbitaraLive") }

    /// Forces night (YES) or day (NO) regardless of the clock.
    static var dark: Bool? {
        UserDefaults.standard.object(forKey: "orbitaraDark") == nil ? nil : UserDefaults.standard.bool(forKey: "orbitaraDark")
    }

    static func sampleProfile(upTo step: OnboardingFlow.Step) -> UserProfile {
        var p = UserProfile()
        p.name = "Asha"
        p.birthDay = 14
        p.birthMonth = 1
        p.birthYear = "1999"
        p.gender = "Female"
        if step > .birthTime { p.birthTime = "06:40" }
        if step > .birthPlace {
            p.birthPlace = "Mumbai, Maharashtra, India"
            p.latitude = 19.076
            p.longitude = 72.8777
            p.timeZoneId = "Asia/Kolkata"
        }
        return p
    }
    #else
    static var onboardingStep: OnboardingFlow.Step? { nil }
    static var aboutStage: Int { 0 }
    static var homeProfile: UserProfile? { nil }
    static var scrollTo: String? { nil }
    static var tab: String? { nil }
    static var askDemo: String? { nil }
    static var readingPreviewDate: Date? { nil }
    static var chartSystem: String? { nil }
    static var tarot: String? { nil }
    static var live: Bool { false }
    static var page: String? { nil }
    static var dark: Bool? { nil }
    static func sampleProfile(upTo step: OnboardingFlow.Step) -> UserProfile { UserProfile() }
    #endif
}
