import SwiftUI

/// Reveals the chart, saves it to the reader's account, then opens Ask.
struct OnboardingFlow: View {
    typealias Step = OnboardingStep

    @Environment(ProfileStore.self) private var profiles
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visit: OnboardingVisit
    @State private var forward = true
    @State private var draft: UserProfile
    /// Which question the "About you" step is on: 0 name, 1 birthday, 2 which describes you.
    @State private var aboutStage: Int
    @State private var showsLogin = false
    @State private var draftLease = ProfileStore.shared.lease
    @State private var draftScope = ProfileStore.shared.onboardingScope
    @State private var saveError = false
    @State private var checkingPermission = false

    private var step: Step { visit.step }

    init() {
        if let preview = DebugLaunch.onboardingStep {
            _visit = State(initialValue: OnboardingVisit(step: preview))
            _draft = State(initialValue: DebugLaunch.sampleProfile(upTo: preview))
            _aboutStage = State(initialValue: DebugLaunch.aboutStage)
            return
        }
        // Starts the review budget's clock on the first open, so the chart reveal minutes later
        // can ask and the first open itself never does.
        _ = EngagementStore.shared
        let saved = OnboardingDraft.load()
        let profile = saved?.profile ?? UserProfile()
        var start = Step.starting(
            saved: saved?.step, needsProfile: ProfileStore.shared.recoveryPhase == .needsProfile,
            signedIn: AuthService.shared.isSignedIn
        )
        if start > .birthday && (profile.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !profile.hasValidBirthDate) {
            start = .birthday
        } else if start > .birthPlace && profile.mayAddBirthPlace {
            start = .birthPlace
        }
        _visit = State(initialValue: OnboardingVisit(step: start))
        _draft = State(initialValue: profile)
        _aboutStage = State(initialValue: profile.name.isEmpty ? 0 :
            min(max(saved?.aboutStage ?? 0, 0), profile.hasValidBirthDate ? 2 : 1))
    }

    var body: some View {
        let presented = visit
        ZStack(alignment: .top) {
            Color.canvas.ignoresSafeArea()
            if step != .welcome {
                OnboardingSky(signName: sunSignName, showPlate: step != .notifications)
            }

            Group {
                switch step {
                case .welcome:
                    WelcomeView(onNext: { next(from: presented) }, onLogin: {
                        if canAct(from: presented) { showsLogin = true }
                    })
                case .birthday:
                    BirthDetailsView(profile: $draft, stage: $aboutStage, onNext: { next(from: presented) })
                case .birthTime:
                    BirthTimeView(profile: $draft, onNext: { next(from: presented) })
                case .birthPlace:
                    BirthPlaceView(profile: $draft, onNext: { next(from: presented) })
                case .focus:
                    FocusView(profile: $draft, onNext: { next(from: presented) })
                case .skyAssembly:
                    ChartBuildingView(profile: draft, onNext: { next(from: presented) })
                case .signup:
                    AuthView(isSignup: true, onBack: { back(from: presented) }, onSuccess: {
                        guard canAct(from: presented, adoptingSignup: true), AuthService.shared.isSignedIn,
                              profiles.authenticationKind == nil, profiles.recoveryPhase == .needsProfile else { return }
                        draftLease = profiles.lease
                        next(from: presented)
                    })
                case .lifeRating:
                    LifeRatingView(profile: $draft, onNext: { afterLifeRating(from: presented) })
                case .notifications:
                    NotificationsAskView(onDone: { finish(from: presented) })
                case .offer:
                    if DebugLaunch.onboardingStep == .offer {
                        OnboardingOfferView(profile: draft, onClose: { move(to: .lifeRating) })
                    } else {
                        Color.clear.task { next(from: presented) }
                    }
                case .finish:
                    VStack(spacing: 14) {
                        if saveError {
                            Text("Your chart is ready. Try saving it again to open Ask.")
                                .textStyle(.todayBody).multilineTextAlignment(.center)
                            PrimaryPill("Try again") { finish(from: presented) }
                        } else {
                            ProgressView("Opening Ask…")
                        }
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .task { finish(from: presented) }
                }
            }
            .id(step)
            .transition(reduceMotion ? .opacity : .cinematicStep(forward: forward))

            if step.showsProgress {
                header(presented)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.16) : .timingCurve(0.16, 1, 0.3, 1, duration: 0.9), value: step)
        .onChange(of: AuthService.shared.profileIdentity) { previous, next in
            if next.isGuest && profiles.onboardingScope == draftScope { draftLease = profiles.lease; save() }
        }
        .alert("Couldn't save your profile", isPresented: Binding(
            get: { saveError && step != .finish }, set: { saveError = $0 }
        )) { Button("OK", role: .cancel) {} } message: {
            Text("Your answers are kept. Please try again after your account has loaded.")
        }
        .onChange(of: draft) { save() }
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
    private func header(_ presented: OnboardingVisit) -> some View {
        HStack {
            Button { back(from: presented) } label: {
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

    private func canAct(from presented: OnboardingVisit, adoptingSignup: Bool = false) -> Bool {
        visit == presented && profiles.onboardingScope == draftScope && profiles.profile == nil &&
            (adoptingSignup || profiles.isCurrent(draftLease))
    }

    private func move(to destination: Step, forward: Bool = true) {
        self.forward = forward
        checkingPermission = false
        visit = OnboardingVisit(step: destination)
        save()
    }

    private func next(from presented: OnboardingVisit) {
        guard canAct(from: presented),
              let following = step.next(signedIn: AuthService.shared.isSignedIn) else { return }
        move(to: following)
    }

    /// One question back inside "About you" first, then one step.
    private func back(from presented: OnboardingVisit) {
        guard canAct(from: presented) else { return }
        if step == .birthday, aboutStage > 0 {
            aboutStage -= 1
        } else if let previous = Step(rawValue: step.rawValue - 1) {
            // A signed-in reader never sees sign-up again (Android does the same).
            move(to: previous == .signup && AuthService.shared.isSignedIn ? .skyAssembly : previous, forward: false)
        }
    }

    /// The notifications step only while iOS has not asked yet; otherwise onboarding ends here.
    private func afterLifeRating(from presented: OnboardingVisit) {
        guard canAct(from: presented), !checkingPermission else { return }
        checkingPermission = true
        Task {
            let needsPrompt = await NotificationsAskView.needed()
            guard canAct(from: presented), !Task.isCancelled else { return }
            checkingPermission = false
            if needsPrompt {
                move(to: .notifications)
            } else {
                finish(from: presented)
            }
        }
    }

    private func finish(from presented: OnboardingVisit) {
        guard canAct(from: presented), AuthService.shared.isSignedIn else { return }
        guard profiles.save(draft, expectedLease: draftLease) else { saveError = true; return }
        router.open(.ask(nil))
        Telemetry.shared.record(.birthProfile)
        OnboardingDraft.clear()
    }

    private func save() {
        guard step.rawValue >= 1, DebugLaunch.onboardingStep == nil, profiles.isCurrent(draftLease) else { return }
        OnboardingDraft(step: step, profile: draft, aboutStage: aboutStage, owner: draftLease.owner).save()
    }
}

/// Onboarding's backdrop (Android: OnboardingSky): the reader's own sign once their birthday is in
/// (Orion before), the tilting star field on the night page, and the warm foot with Pegasus.
struct OnboardingSky: View {
    var signName: String?
    var showPlate: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let plate = signName.flatMap { SkyPlate.forSign($0) } ?? .orion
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
