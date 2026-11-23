import SwiftUI

/// Onboarding (Android: ui/onboarding/OnboardingScreen.kt): welcome, four questions, the chart,
/// then sign-up, the offer, the life rating and the notifications ask.
struct OnboardingFlow: View {
    enum Step: Int, CaseIterable, Codable {
        case welcome, birthday, birthTime, birthPlace, focus, skyAssembly, signup, offer, lifeRating, notifications

        /// The four questions between welcome and the chart show the back button and progress.
        var showsProgress: Bool { (1 ... 4).contains(rawValue) }
    }

    @Environment(ProfileStore.self) private var profiles
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step: Step
    @State private var forward = true
    @State private var draft: UserProfile
    /// Which question the "About you" step is on: 0 name, 1 birthday, 2 which describes you.
    @State private var aboutStage: Int
    @State private var showsLogin = false
    @State private var draftLease = ProfileStore.shared.lease
    @State private var saveError = false

    init() {
        if let preview = DebugLaunch.onboardingStep {
            _step = State(initialValue: preview)
            _draft = State(initialValue: DebugLaunch.sampleProfile(upTo: preview))
            _aboutStage = State(initialValue: DebugLaunch.aboutStage)
            return
        }
        // Any progress from a previous, abandoned run. A resumed draft never lands past the chart:
        // that is the right place to pick the story back up.
        // Starts the review budget's clock on the first open, so the chart reveal minutes later
        // can ask and the first open itself never does.
        _ = EngagementStore.shared
        let saved = OnboardingDraft.load()
        _step = State(initialValue: min(saved?.step ?? (ProfileStore.shared.recoveryPhase == .needsProfile ? .birthday : .welcome), .skyAssembly))
        _draft = State(initialValue: saved?.profile ?? UserProfile())
        _aboutStage = State(initialValue: saved?.aboutStage ?? 0)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.canvas.ignoresSafeArea()
            if step != .welcome {
                OnboardingSky(signName: sunSignName, showPlate: step != .notifications)
            }

            Group {
                switch step {
                case .welcome:
                    WelcomeView(onNext: next, onLogin: { showsLogin = true })
                case .birthday:
                    BirthDetailsView(profile: $draft, stage: $aboutStage, onNext: next)
                case .birthTime:
                    BirthTimeView(profile: $draft, onNext: next)
                case .birthPlace:
                    BirthPlaceView(profile: $draft, onNext: next)
                case .focus:
                    FocusView(profile: $draft, onNext: next)
                case .skyAssembly:
                    ChartBuildingView(profile: draft, onNext: next)
                case .signup:
                    AuthView(isSignup: true, onBack: back, onSuccess: { draftLease = profiles.lease; next() })
                case .lifeRating:
                    LifeRatingView(profile: $draft, onNext: afterLifeRating)
                case .notifications:
                    NotificationsAskView(onDone: finish)
                case .offer:
                    // The 3-day free trial first, for accounts Apple still offers it to; "See all
                    // plans" (and everyone else) gets the full Pro paywall.
                    OnboardingOfferView(profile: draft, onClose: next)
                }
            }
            .id(step)
            .transition(reduceMotion ? .opacity : .cinematicStep(forward: forward))

            if step.showsProgress {
                header
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.16) : .timingCurve(0.16, 1, 0.3, 1, duration: 0.9), value: step)
        .onChange(of: AuthService.shared.profileIdentity) { previous, next in
            if previous.isGuest && next.isGuest { draftLease = profiles.lease; save() }
        }
        .alert("Couldn't save your profile", isPresented: $saveError) { Button("OK", role: .cancel) {} } message: {
            Text("Your answers are kept. Please try again after your account has loaded.")
        }
        .onChange(of: draft) { save() }
        .onChange(of: step) { save() }
        .onChange(of: aboutStage) { save() }
        .fullScreenCover(isPresented: $showsLogin) {
            AuthView(
                isSignup: false,
                onBack: { showsLogin = false },
                onSuccess: { showsLogin = false },
                onNeedsProfile: {
                    showsLogin = false
                    // Root recovery starts the matching account's profile flow.
                    if profiles.isCurrent(draftLease) { draftLease = profiles.lease }
                }
            )
        }
    }

    /// Back, and the arc of progress. The arc opens already a fifth full: the welcome step counts,
    /// and a journey that has visibly begun is far more often finished.
    private var header: some View {
        HStack {
            Button(action: back) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.inkSecondary)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Back")
            Spacer()
            OrbitalProgress(step: min(max(step.rawValue, 1), 5), steps: 6)
                .frame(width: 180)
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 10)
        .padding(.top, 4)
    }

    private var sunSignName: String? {
        guard (1 ... 12).contains(draft.birthMonth), (1 ... 31).contains(draft.birthDay) else { return nil }
        return SunSign.name(month: draft.birthMonth, day: draft.birthDay)
    }

    private func next() {
        forward = true
        if let following = Step(rawValue: step.rawValue + 1) {
            step = following == .signup && AuthService.shared.isSignedIn ? .offer : following
        } else {
            finish()
        }
    }

    /// One question back inside "About you" first, then one step.
    private func back() {
        forward = false
        if step == .birthday, aboutStage > 0 {
            aboutStage -= 1
        } else if let previous = Step(rawValue: step.rawValue - 1) {
            // A signed-in reader never sees sign-up again (Android does the same).
            step = previous == .signup && AuthService.shared.isSignedIn ? .skyAssembly : previous
        }
    }

    /// The notifications step only while iOS has not asked yet; otherwise onboarding ends here.
    private func afterLifeRating() {
        Task {
            if await NotificationsAskView.needed() {
                forward = true
                step = .notifications
            } else {
                finish()
            }
        }
    }

    private func finish() {
        guard profiles.save(draft, expectedLease: draftLease) else { saveError = true; return }
        Telemetry.shared.record(.birthProfile)
        OnboardingDraft.clear()
    }

    private func save() {
        guard step.rawValue >= 1, DebugLaunch.onboardingStep == nil, profiles.isCurrent(draftLease) else { return }
        OnboardingDraft(step: step, profile: draft, aboutStage: aboutStage, owner: draftLease.owner).save()
    }
}

extension OnboardingFlow.Step: Comparable {
    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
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

extension AnyTransition {
    /// The step-to-step choreography (Android: cinematic/OnboardingTransitions.kt): a camera moving
    /// through space, not a page turning. Forward, the outgoing step gathers and passes the camera
    /// (scales past 1, lifts, fades in 320 ms) while the incoming one approaches from depth
    /// (0.94 → 1) and settles upward, resolving to full opacity after a 240 ms hand-off. Back is
    /// the same shot in reverse. There is deliberately no sideways slide: depth reads as travel.
    static func cinematicStep(forward: Bool) -> AnyTransition {
        let direction: CGFloat = forward ? 1 : -1
        let enter = AnyTransition.opacity.animation(.timingCurve(0.05, 0.7, 0.1, 1, duration: 0.56).delay(0.24))
            .combined(with: AnyTransition.scale(scale: forward ? 0.94 : 1.06)
                .combined(with: .offset(y: direction * 46))
                .animation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.9).delay(0.18)))
        let exit = AnyTransition.opacity.animation(.timingCurve(0.3, 0, 0.8, 0.15, duration: 0.32))
            .combined(with: AnyTransition.scale(scale: forward ? 1.07 : 0.93)
                .combined(with: .offset(y: -direction * 38))
                .animation(.timingCurve(0.3, 0, 0.8, 0.15, duration: 0.52)))
        return .asymmetric(insertion: enter, removal: exit)
    }
}
