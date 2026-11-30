import Foundation

nonisolated enum OnboardingStep: Int, CaseIterable, Codable, Comparable, Sendable {
    // Raw values are used by saved drafts.
    case welcome, birthday, birthTime, birthPlace, focus, skyAssembly, signup, offer, lifeRating, notifications, finish

    var showsProgress: Bool { (1...4).contains(rawValue) }

    static func starting(saved: Self?, needsProfile: Bool, signedIn: Bool = false) -> Self {
        guard let saved else { return needsProfile ? .birthday : .welcome }
        guard signedIn else { return min(saved, .skyAssembly) }
        switch saved {
        case .signup, .offer: return .finish
        default: return saved
        }
    }

    func next(signedIn: Bool) -> Self? {
        switch self {
        case .skyAssembly: signedIn ? .finish : .signup
        case .signup, .offer: signedIn ? .finish : nil
        case .notifications, .finish: nil
        default: Self(rawValue: rawValue + 1)
        }
    }

    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// A callback belongs to a single presentation, including when the same step is reopened.
nonisolated struct OnboardingVisit: Equatable, Sendable {
    let step: OnboardingStep
    private let id = UUID()
}
