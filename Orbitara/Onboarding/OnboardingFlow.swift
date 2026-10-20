import SwiftUI

/// Onboarding (Android: ui/onboarding/OnboardingScreen.kt): welcome, four questions, the chart,
/// then sign-up, the offer, the life rating and the notifications ask. Steps not yet ported show
/// a stand-in that moves on (see PORTING.md).
struct OnboardingFlow: View {
    enum Step: Int, CaseIterable {
        case welcome, birthday, birthTime, birthPlace, focus, skyAssembly, signup, offer, lifeRating, notifications
    }

    @Environment(ProfileStore.self) private var profiles
    @State private var step: Step = .welcome
    @State private var forward = true
    @State private var draft = UserProfile()

    var body: some View {
        ZStack {
            Color.canvas.ignoresSafeArea()
            Group {
                switch step {
                case .welcome:
                    WelcomeView(onNext: next, onLogin: {})
                default:
                    PendingStep(step: step, onNext: next)
                }
            }
            .id(step)
            .transition(.asymmetric(
                insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)
            ))
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.86), value: step)
    }

    private func next() {
        forward = true
        if let following = Step(rawValue: step.rawValue + 1) {
            step = following
        } else {
            profiles.save(draft)
        }
    }
}

/// Stand-in for an onboarding step that has not been ported yet.
private struct PendingStep: View {
    let step: OnboardingFlow.Step
    let onNext: () -> Void

    var body: some View {
        ZStack {
            OnboardingSky(signName: nil, showPlate: true)
            VStack(spacing: 18) {
                Eyebrow("Coming to iPhone")
                Text(String(describing: step).capitalized)
                    .textStyle(.heroHeadline)
                    .foregroundStyle(.ink)
                PrimaryPill("Continue", action: onNext)
            }
        }
    }
}

/// Onboarding's backdrop (Android: OnboardingSky): the reader's own sign once their birthday is in
/// (Orion before), the tilting star field on the night page, and the warm foot with Pegasus.
struct OnboardingSky: View {
    var signName: String?
    var showPlate: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let plate = signName.flatMap(SkyPlate.forSign) ?? .orion
        ZStack {
            if colorScheme == .dark { GyroStarfield() }
            EngravedSky(plate: showPlate ? plate : nil, placement: .headerEnd, intensity: showPlate ? 0.42 : 0)
            LowerSky(plate: .pegasus, intensity: 0.4)
        }
    }
}
