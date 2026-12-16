import Combine
import OrbitaraCore
import SwiftUI

struct AskView: View {
    let profile: UserProfile
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var intimacyFive: [String] = []
    @State private var intimacyAll = false
    @State private var model = AskModel(measure: { measurement in
        switch measurement {
        case .started(let owner, let category, let length):
            Telemetry.shared.record(.reading(.ask, completed: false), owner: owner)
            Telemetry.shared.record(.question(category: category, length: length), owner: owner)
        case .completed(let owner, let milliseconds, let followUp):
            Telemetry.shared.record(.reading(.ask, completed: true), owner: owner)
            Telemetry.shared.record(.answer(milliseconds: milliseconds, followUp: followUp), owner: owner)
        }
    })
    @AppStorage(ReadingPreferences.key) private var questionLanguage = ReadingPreferences.language
    @State private var questionDay = localQuestionDay()
    private var shouldRefreshDailyBalance: Bool {
        router.tab == .ask && scenePhase == .active && AccountState.shared.serverPremium &&
            !model.isBusy && AccountState.shared.dailyQuestionsRemaining == nil
    }
    /// A new order for the empty page's questions on every visit (as on Android): set when the
    /// tab is opened, the topic changes or the app returns to the foreground.
    @State private var questionShuffle = UInt64.random(in: 1...UInt64.max)
    private enum InputSheet: String, Identifiable { case library, voice, person; var id: String { rawValue } }
    private struct PresentedInput { let kind: InputSheet; let lease: ProfileSessionLease; let requestID: UUID? }
    @State private var inputSheet: InputSheet?
    @State private var presentedInput: PresentedInput?
    private var showsLibrary: Bool {
        get { inputSheet == .library }
        nonmutating set { if newValue { inputSheet = .library } else if inputSheet == .library { inputSheet = nil } }
    }
    private var showsVoice: Bool {
        get { inputSheet == .voice }
        nonmutating set { if newValue { inputSheet = .voice } else if inputSheet == .voice { inputSheet = nil } }
    }
    private var showsPerson: Bool {
        get { inputSheet == .person }
        nonmutating set { if newValue { inputSheet = .person } else if inputSheet == .person { inputSheet = nil } }
    }
    @State private var saveError: String?
    @State private var reportTarget: AnswerReportTarget?
    @State private var recoveryToRemove: ProfileSessionLease?
    @State private var draftToReplace: UUID?
    @State private var showsLogin = false
    @State private var showsQuestions = false
    @State private var paywall: PaywallView.Reason?
    @State private var showsInvite = false
    @State private var offeredInviteOwner: String?
    @State private var milestoneLine: String?
    @State private var presentationSurface = QuietPresentationSurface()
    @FocusState private var composing: Bool

    var body: some View {
        NavigationStack {
            askContent
            .sheet(isPresented: $showsQuestions) { QuestionStoreView(fromAsk: true) }
            .sheet(item: $reportTarget, onDismiss: {
                presentPersonIfNeeded()
                consumePrefill()
            }) { AnswerReportView(target: $0) }
            .onChange(of: ProfileStore.shared.lease) { reportTarget = nil }
            .sheet(item: $paywall) { PaywallView(reason: $0) }
            .sheet(isPresented: $showsInvite, onDismiss: dismissInvite) { inviteSheet }
            .fullScreenCover(isPresented: $showsLogin) {
                AuthView(isSignup: false, onBack: { showsLogin = false }, onSuccess: { showsLogin = false },
                         onNeedsProfile: {
                             showsLogin = false
                         })
            }
            .task(id: ProfileStore.shared.lease) { await leaseChanged() }
            .onChange(of: router.askPrefill) { consumePrefill() }
            .onChange(of: router.askDraftID) { consumePrefill() }
            .onChange(of: model.personRequestID) { presentPersonIfNeeded() }
            .onChange(of: model.canStartQuestion) { if model.canStartQuestion { consumePrefill() } }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)
                .merge(with: NotificationCenter.default.publisher(for: .NSCalendarDayChanged))) { _ in
                questionDay = Self.localQuestionDay()
            }
            .onChange(of: router.tab) { _, tab in
                model.deepAnalysis = false
                if tab != .ask { rememberShownSuggestions(); model.cancelPersonRequest(); offeredInviteOwner = nil; showsInvite = false; milestoneLine = nil; showsVoice = false; showsLibrary = false; showsPerson = false; reportTarget = nil; composing = false }
                else { questionShuffle = UInt64.random(in: 1...UInt64.max); consumePrefill() }
            }
            .onChange(of: scenePhase) {
                if scenePhase != .active { offeredInviteOwner = nil; showsInvite = false; milestoneLine = nil }
                if scenePhase == .background { rememberShownSuggestions(); model.cancelPersonRequest(); inputSheet = nil }
                else if scenePhase == .active {
                    questionDay = Self.localQuestionDay(); questionShuffle = UInt64.random(in: 1...UInt64.max)
                    consumePrefill(); presentPersonIfNeeded()
                }
            }
            .task(id: model.completedReading) { await readingDidComplete() }
            .task(id: shouldRefreshDailyBalance ? questionDay : nil) {
                guard shouldRefreshDailyBalance else { return }
                await model.refreshAccount()
            }
            .task(id: milestoneLine) {
                guard milestoneLine != nil else { return }
                do { try await Task.sleep(for: .seconds(3)) } catch { return }
                milestoneLine = nil
            }
            .overlay(alignment: .top) {
                if let milestoneLine { Text(milestoneLine).textStyle(.todayCaption).padding(12).background(Color.card, in: Capsule()).padding(.top, 8).accessibilityAddTraits(.updatesFrequently) }
            }
            .background(QuietPresentationProbe(surface: presentationSurface).frame(width: 0, height: 0))
            .appliesNavigationInset()
        }
        .measuresNavigationInset()
        // Outside the navigation stack, so it sits above the app's dock rather than behind it.
        .safeAreaInset(edge: .bottom, spacing: 0) { composer }
    }

    private var askContent: some View {
        ZStack {
            Color.canvas.ignoresSafeArea()
            // The plate only on the welcome state; long answers sit on quiet paper (Android).
            if model.messages.isEmpty {
                EngravedSky(plate: SkyRotation.forSlot("ask"), placement: .headerEnd, intensity: 0.22)
                    .transition(.opacity)
            }
            VStack(spacing: 0) {
                topics
                conversation
            }
        }
        .navigationTitle("Orbitara astrologer")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                questionBalanceButton
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                AskEraserButton(model: model)
                Button {
                    composing = false
                    showsLibrary = true
                } label: {
                    Image(systemName: "books.vertical")
                }
                .accessibilityLabel("See all questions")
                .disabled(!model.canStartQuestion)
            }
        }
        .sheet(item: $inputSheet, onDismiss: inputDismissed) { sheet in
            Group {
                switch sheet {
                case .library:
                    AskLibrary(category: model.category, isPremium: model.isPremium, day: questionDay,
                               questionLanguage: questionLanguage) { question, category in
                        guard router.tab == .ask, scenePhase == .active else { return }
                        showsLibrary = false
                        router.askDraft(question, topic: category)
                    }
                case .voice:
                    VoiceInputSheet { words in
                        guard model.canStartQuestion, router.tab == .ask, scenePhase == .active else { return }
                        router.askDraft(words, topic: model.category)
                    }
                case .person:
                    let requestID = model.personRequestID
                    PersonEditor(questionToResume: model.questionAwaitingPerson, onSaved: { savedSession in
                        guard let requestID else { return }
                        guard savedSession == ProfileStore.shared.lease, router.tab == .ask, scenePhase == .active else {
                            model.cancelPersonRequest(expectedRequestID: requestID); return
                        }
                        model.resumeWithPerson(expectedRequestID: requestID)
                    })
                }
            }
            .onAppear { presentedInput = PresentedInput(kind: sheet, lease: ProfileStore.shared.lease, requestID: model.personRequestID) }
        }
        .alert("Couldn’t save reading", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
            Button("OK", role: .cancel) { saveError = nil }
        } message: { Text(saveError ?? "Please try again.") }
        .alert("Replace your Ask draft?", isPresented: Binding(
            get: { draftToReplace != nil && draftToReplace == router.askDraftID && router.tab == .ask },
            set: { if !$0 { draftToReplace = nil } }), presenting: draftToReplace) { id in
            Button("Keep current draft", role: .cancel) {
                if router.askDraftID == id { router.cancelAutomaticSend() }
            }
            Button("Use new question") {
                if router.askDraftID == id { consumePrefill(replacingDraft: true) }
            }
        } message: { _ in
            Text("Keep what you were writing or replace it with the suggested question.")
        }
        .confirmationDialog("Remove this Ask recovery?", isPresented: Binding(
            get: { recoveryToRemove != nil }, set: { if !$0 { recoveryToRemove = nil } }),
            titleVisibility: .visible, presenting: recoveryToRemove) { lease in
            Button("Remove recovery", role: .destructive) { model.removeRecovery(expected: lease) }
        } message: { _ in
            Text("This removes the saved request from this iPhone. An outstanding reply may become unavailable here.")
        }
    }

    private var questionBalanceButton: some View {
        let title: String = if model.isPremium {
            (AccountState.shared.serverPremium ? AccountState.shared.dailyQuestionsRemaining : nil)
                .map { "\($0) left today" } ?? "Questions"
        } else {
            model.questionsAvailable.map { $0 == 1 ? "1 question" : "\($0) questions" } ?? "Questions"
        }
        return Button { showsQuestions = true } label: {
            Text(title).textStyle(.todayCaption).foregroundStyle(.inkSecondary).frame(minHeight: 44)
        }
        .accessibilityHint("View your question balance and packs")
        .disabled(model.isBusy)
    }

    private var inviteSheet: some View {
        NavigationStack {
            InviteView(profile: profile, hostTab: .ask)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Not now") { showsInvite = false } } }
        }
    }

    private func dismissInvite() {
        if offeredInviteOwner == AuthService.shared.accountKey, router.tab == .ask,
           scenePhase == .active, !InvitationStore.shared.shareCounter.shared { InvitationStore.shared.dismissed(.invite) }
        offeredInviteOwner = nil
    }

    private func readingDidComplete() async {
        guard let completed = model.completedReading,
              let moment = EngagementStore.shared.recordReading(owner: completed.owner, requestID: completed.requestID) else { return }
        guard router.tab == .ask, scenePhase == .active else { return }
        milestoneLine = moment.line
        guard moment.invite else { return }
        do { try await Task.sleep(for: .seconds(1.8)) } catch { return }
        guard !Task.isCancelled, model.completedReading == completed,
              completed.owner == AuthService.shared.accountKey else { return }
        guard router.tab == .ask, scenePhase == .active, !model.isBusy, !composing,
              model.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        guard inputSheet == nil, presentedInput == nil, !showsLogin, !showsQuestions, !showsInvite,
              paywall == nil, saveError == nil, reportTarget == nil else { return }
        guard presentationSurface.available, !PurchaseService.shared.checkoutInProgress,
              InvitationStore.shared.claimHighPoint() else { return }
        offeredInviteOwner = completed.owner
        showsInvite = true
    }

    private var topics: some View {
        VStack(spacing: 0) {
            ScrollViewReader { strip in
                ScrollView(.horizontal) {
                    HStack(spacing: 24) {
                        ForEach(AskQuestionBank.shared.askTabsFor(adult: profile.isAdult), id: \.self) { topic in
                            Button {
                                model.setCategory(topic)
                            } label: {
                                VStack(alignment: .leading, spacing: 7) {
                                    HStack(alignment: .top, spacing: 3) {
                                        Text(AskQuestionBank.shared.tabLabel(tab: topic)).textStyle(.heroHeadline.size(20, lineHeight: 26))
                                        if topic == "Intimacy" { Text("PRO").textStyle(.todayCaption).foregroundStyle(.gold) }
                                    }
                                    Rectangle().fill(model.category == topic ? Color.gold : .clear)
                                        .frame(width: 24, height: 2)
                                }
                                .foregroundStyle(model.category == topic ? .ink : .inkMuted)
                                .frame(minHeight: 44)
                            }
                            .buttonStyle(.orbitaraRowPress)
                            .disabled(!model.canStartQuestion)
                            .accessibilityAddTraits(model.category == topic ? .isSelected : [])
                            .sensoryFeedback(.selection, trigger: model.category == topic)
                            .id(topic)
                        }
                    }
                    .padding(.horizontal, 24)
                }
                .scrollIndicators(.hidden)
                // The chosen topic is always in view, also when it was picked from elsewhere.
                .onAppear { strip.scrollTo(model.category, anchor: .center) }
                .onChange(of: model.category) { _, topic in
                    withAnimation(OrbitaraMotion.animation(.standard, reduced: reduceMotion)) { strip.scrollTo(topic, anchor: .center) }
                }
            }
            if let person = YourPersonStore.shared.current {
                Button { showsPerson = true } label: {
                    Text("with \(person.firstName)").textStyle(.ritual.size(16, lineHeight: 22))
                        .foregroundStyle(.gold).frame(minHeight: 44)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 24)
                .disabled(model.isBusy)
                .accessibilityLabel("My person: \(person.name). Change my person")
            }
            Hairline()
        }
    }

    private var conversation: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 26) {
                    if model.messages.isEmpty { emptyState }
                    ForEach(model.messages) { message in messageView(message) }
                    if let activity = model.readingActivity {
                        AskReadingStatus(activity: activity)
                    }
                    if model.isResolvingPerson {
                        ProgressView("Loading your person's details…").textStyle(.todayBody)
                            .frame(minHeight: 44).accessibilityAddTraits(.updatesFrequently)
                    }
                    if let notice = model.notice {
                        noticeCard(notice)
                    }
                    if model.canStartQuestion { askMeNext }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(24)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: model.messages.last?.id) { previous, _ in
                if previous == nil, DebugLaunch.askDemo != nil, !DebugLaunch.live { return }
                guard let last = model.messages.last else { return }
                if last.isUser { scroll.scrollTo("bottom", anchor: .bottom) }
                else { scroll.scrollTo(last.id, anchor: .top) }
            }
            .onChange(of: model.isLoading) { _, loading in
                if loading || model.messages.last?.isUser == true {
                    scroll.scrollTo("bottom", anchor: .bottom)
                }
            }
            .onChange(of: model.isResolvingPerson) { scroll.scrollTo("bottom", anchor: .bottom) }
            .onChange(of: model.personRequestID) { scroll.scrollTo("bottom", anchor: .bottom) }
        }
    }

    /// The same question read again as a Deep Reading, under the newest answer that was not
    /// already deep. No suggested follow-ups: the answer ends with its own question to the reader.
    @ViewBuilder private var askMeNext: some View {
        let deeper = model.messages.last.flatMap { last in model.deepQuestion(for: last.id).map { _ in last.id } }
        if deeper != nil {
            VStack(alignment: .leading, spacing: 0) {
                if let deeper {
                    Button {
                        guard router.tab == .ask, scenePhase == .active, model.canStartQuestion else { return }
                        Telemetry.shared.record(.feature(.askDeepReading))
                        if model.isPremium { model.submitDeeper(profile: profile, messageID: deeper) }
                        else { paywall = .deepReading }
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Read this deeper")
                                    .textStyle(OrbitaraTextStyle(face: .serif, weight: .medium, size: 18, lineHeight: 24, tracking: 0))
                                    .foregroundStyle(.gold)
                                if model.isPremium {
                                    Text("Uses 1 question").textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "arrow.up.right").font(.system(size: 15)).foregroundStyle(.gold)
                        }
                        .padding(.vertical, 14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.orbitaraRowPress)
                    .disabled(!model.canStartQuestion || router.tab != .ask || scenePhase != .active)
                    .accessibilityHint(model.isPremium ? "Ask the same question as a Deep Reading" : "See what Deep Reading adds with Orbitara Pro")
                }
            }
        }
    }

    /// Android's SystemNoticeCard: the orbit mark, a serif title, the line, and one action.
    private func noticeCard(_ notice: AskNotice) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "circle.circle")
                    .font(.system(size: 16))
                    .foregroundStyle(notice.kind == .allowance || notice.kind == .dailyCap || notice.kind == .signIn ? Color.gold : Color.inkMuted)
                Text(model.canContinueAfterFunding ? "Question ready" : notice.title)
                    .textStyle(OrbitaraTextStyle(face: .serif, weight: .medium, size: 19, lineHeight: 24, tracking: 0))
                    .foregroundStyle(.ink)
            }
            Text(model.canContinueAfterFunding ? "Your saved question is ready to continue." : notice.text)
                .textStyle(.bodyMedium.size(14.5, lineHeight: 21))
                .foregroundStyle(.inkSecondary)
                .padding(.top, 8)
            switch notice.kind {
            case .retry:
                if let retryAt = notice.retryAt {
                    TimelineView(.periodic(from: .now, by: 1)) { clock in
                        let seconds = max(0, Int(ceil(retryAt.timeIntervalSince(clock.date))))
                        SecondaryPill(title: seconds > 0 ? "Try again in \(seconds)s" : "Try again", action: model.retry)
                            .disabled(seconds > 0 || model.isBusy)
                    }.padding(.top, 16)
                } else {
                    SecondaryPill(title: "Try again", action: model.retry)
                        .disabled(model.isBusy)
                        .padding(.top, 16)
                }
            case .signIn:
                SecondaryPill(title: "Log In") { showsLogin = true }
                    .padding(.top, 16)
            case .allowance, .dailyCap:
                // A reader's coupon (NEW15 with its clock, or COMEBACK10) rides on the out-of-questions
                // and Pro cards; the reader applies it on the Pro page (Android: SystemNoticeCard).
                let coupon = notice.kind == .allowance && !model.canContinueAfterFunding ? CouponStore.shared.entry : nil
                let source = notice.funding == .question ? "ask_out_of_credits" : "ask_premium_required"
                if let coupon {
                    Button {
                        CouponStore.shared.noteTap(coupon, source: source)
                        paywall = notice.funding == .question ? .questions : model.category == "Intimacy" ? .intimacy : .deepReading
                    } label: {
                        EntryCouponLines(coupon: coupon, lineStyle: .todayCaption.size(14, lineHeight: 19).weight(.semibold), lineColor: .gold)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens Orbitara Pro")
                    .padding(.top, 12)
                }
                if model.canContinueAfterFunding {
                    PrimaryPill("Continue saved question", action: model.retry).padding(.top, 16)
                } else if notice.funding == .question {
                    PrimaryPill("View question options") { showsQuestions = true }.padding(.top, 16)
                } else {
                    PrimaryPill("See what's included") {
                        CouponStore.shared.noteTap(coupon, source: source)
                        paywall = model.category == "Intimacy" ? .intimacy : .deepReading
                    }
                    .padding(.top, 16)
                }
            case .configuration:
                EmptyView()
            case .person:
                PrimaryPill("Add their details") { presentPersonIfNeeded() }.padding(.top, 16)
            case .personLookup:
                PrimaryPill("Try loading saved details", action: model.retryPersonLookup).padding(.top, 16)
                SecondaryPill(title: "Keep editing my question") { model.cancelPersonRequest(); composing = true }.padding(.top, 10)
            case .recovery:
                SecondaryPill(title: "Try again", action: model.retryRecoveryStorage).padding(.top, 16)
            }
            if model.hasPendingRecovery, notice.funding == nil, notice.kind != .retry, notice.kind != .recovery {
                SecondaryPill(title: "Continue original question", action: model.retry).padding(.top, 10)
            }
            if model.needsRecoveryAttention {
                Button("Remove recovery", role: .destructive) { recoveryToRemove = ProfileStore.shared.lease }
                    .buttonStyle(.plain)
                    .foregroundStyle(.inkSecondary)
                    .textStyle(.todayCaption)
                    .frame(minHeight: 44)
                    .disabled(model.isBusy)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: shape)
        .overlay(shape.strokeBorder(Color.hairline, lineWidth: 0.8))
        .accessibilityElement(children: .contain)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Five intimacy questions, a new five each time the tab is opened.
            Color.clear.frame(height: 0).task(id: model.category) {
                intimacyAll = false
                if model.category == "Intimacy" { intimacyFive = AskQuestionBank.shared.intimacyShuffled(count: 5) }
                questionShuffle = UInt64.random(in: 1...UInt64.max)
            }
            if model.category == "Love", YourPersonStore.shared.current == nil {
                Text("Someone specific?").textStyle(.heroHeadline.size(32, lineHeight: 38)).foregroundStyle(.ink)
                Text("Add their name and birthday for questions about the two of you. Questions about your own love life can use your chart alone.")
                    .textStyle(.todayBody.size(15, lineHeight: 22)).foregroundStyle(.inkSecondary)
                PrimaryPill("Add someone") { composing = false; showsPerson = true }
                Text("Or, just you").textStyle(.ritual.size(19, lineHeight: 24)).foregroundStyle(.inkMuted)
            } else {
                Text(greeting).textStyle(.heroHeadline.size(40, lineHeight: 44)).foregroundStyle(.ink)
                Text("Ask about love, work, money or timing — or what to text back, what to decide, what to do next. Every answer is read from your own chart.")
                    .textStyle(.todayBody).foregroundStyle(.inkSecondary)
            }
            VStack(alignment: .leading, spacing: 0) {
                Hairline()
                ForEach(suggestions, id: \.self) { question in
                    questionButton(question) {
                        if model.category == "Intimacy", !model.isPremium { paywall = .intimacy }
                        else { model.submit(profile: profile, question: question) }
                    }
                    Hairline()
                }
                // The whole bank, one tap away: the library on this topic, or on Intimacy (which
                // the library does not hold) every question in place.
                if model.category != "Intimacy" || (profile.isAdult && !intimacyAll) {
                    Button {
                        if model.category == "Intimacy" { intimacyAll = true }
                        else { showsLibrary = true }
                    } label: {
                        Text("See all questions")
                            .font(OrbitaraFont.sans(15, .medium))
                            .foregroundStyle(.gold)
                            .frame(minHeight: 48, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.orbitaraRowPress)
                    .disabled(!model.canStartQuestion)
                }
            }
        }
    }

    /// Android's capsule: ideas, words, then voice for an empty draft or Send for written words.
    private var composer: some View {
        let draft = model.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let overLength = draft.utf16.count > AskModel.maxQuestionLength
        let words = model.isPremium ? 0 : AskModel.wordCount(draft)
        let needsShorterDraft = !model.isPremium && words > AskModel.freeQuestionWordLimit
        let canSend = model.canStartQuestion && !overLength && !needsShorterDraft
        return VStack(spacing: 8) {
            composerSuggestions
            if model.isPremium {
                Toggle("Deep reading", isOn: $model.deepAnalysis)
                    .textStyle(.todayCaption).tint(.gold)
                    .disabled(!model.canStartQuestion)
                    .padding(.horizontal, 6)
            }
            HStack(alignment: .bottom, spacing: 8) {
                Button {
                    composing = false
                    showsLibrary = true
                } label: {
                    Image(systemName: "safari").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Question ideas")
                .disabled(!model.canStartQuestion)
                TextField("Ask your astrologer…", text: $model.draft, axis: .vertical)
                    .disabled(model.isResolvingPerson || model.personRequestID != nil)
                    .lineLimit(1 ... 5)
                    .textStyle(.todayBody)
                    .focused($composing)
                    .submitLabel(.send)
                    .onSubmit {
                        guard canSend else { return }
                        composing = false
                        model.submit(profile: profile)
                    }
                    .padding(.vertical, 9)
                    .accessibilityLabel("Your question")
                let empty = draft.isEmpty
                Button {
                    composing = false
                    if empty {
                        showsVoice = true
                    } else { model.submit(profile: profile) }
                } label: {
                    Image(systemName: empty ? "mic" : "arrow.up.circle.fill")
                        .font(.system(size: empty ? 20 : 32))
                        .foregroundStyle(canSend ? Color.gold : Color.inkMuted)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(empty ? "Ask with your voice" : "Send question")
                .disabled(!canSend)
                .sensoryFeedback(.impact(weight: .light), trigger: model.messages.count)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(composing ? Color.gold.opacity(0.7) : Color.hairline, lineWidth: 0.8))
            questionLengthNote(words: words, overLength: overLength)
        }
        .foregroundStyle(.ink)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }

    @ViewBuilder private func questionLengthNote(words: Int, overLength: Bool) -> some View {
        if overLength || words > 200 {
            let caption = overLength ? "Keep your question to \(AskModel.maxQuestionLength.formatted()) characters or fewer."
                : "\(words) / \(AskModel.freeQuestionWordLimit) words on the free plan"
            VStack(alignment: .leading, spacing: 0) {
                Text(caption).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                if words > AskModel.freeQuestionWordLimit && !overLength && AuthService.shared.isSignedIn {
                    Button {
                        composing = false
                        paywall = .longerQuestions
                    } label: {
                        Text("See Pro for longer questions")
                            .textStyle(.todayCaption.weight(.medium)).frame(minHeight: 44)
                    }
                    .buttonStyle(.plain).foregroundStyle(.gold)
                    .disabled(!model.canStartQuestion)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
        }
    }

    @ViewBuilder private var composerSuggestions: some View {
        let suggestions = suggestedDrafts
        if !suggestions.isEmpty {
            VStack(spacing: 0) {
                ForEach(suggestions, id: \.question) { suggestion in
                    Button {
                        guard composing, model.canStartQuestion else { return }
                        model.setCategory(suggestion.category)
                        model.draft = suggestion.question
                    } label: {
                        HStack {
                            Text(suggestion.question)
                                .textStyle(.todayCaption)
                                .foregroundStyle(.ink)
                                .lineLimit(2)
                            Spacer(minLength: 8)
                            Image(systemName: "arrow.up.left").foregroundStyle(.inkMuted)
                        }
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Fills your Ask draft")
                }
            }
            .background(Color.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.hairline, lineWidth: 0.8))
        }
    }

    private var suggestedDrafts: [ComposerSuggestion] {
        let typed = model.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard composing, model.canStartQuestion, typed.count >= 3 else { return [] }
        var topicsByQuestion: [String: String] = [:]
        var pool: [String] = []
        for topic in AskQuestionBank.shared.topics where !topic.isPro || model.isPremium {
            let questions = FeaturedQuestions.shared.discovery(topic: topic, personName: YourPersonStore.shared.current?.firstName,
                language: questionLanguage, day: 0, count: Int32.max)
            for question in questions where topicsByQuestion[question] == nil && question.caseInsensitiveCompare(typed) != .orderedSame {
                topicsByQuestion[question] = topic.askCategory
                pool.append(question)
            }
        }
        return AskQuestionBank.shared.suggest(typed: typed, pool: pool, limit: 4).compactMap { question in
            topicsByQuestion[question].map { ComposerSuggestion(question: question, category: $0) }
        }
    }

    private struct ComposerSuggestion {
        let question: String
        let category: String
    }

    /// Set like a consultation, not a chat (Android AskUserLine / answer): the question written
    /// at the top of the reading in the serif, then the astrologer's answer in the reading face
    /// with a quiet footer of words.
    @ViewBuilder private func messageView(_ message: AskMessage) -> some View {
        if message.isUser {
            UserBubble(text: message.text)
                .padding(.top, 12)
        } else {
            answerView(message)
        }
    }

    private func answerView(_ message: AskMessage) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            AstrologerHeader(confirmedDeep: message.answer?.readingDepth == .deep)
            // Selectable like a page, so a reader can still copy a line without a Copy button.
            // A little larger and airier than Today's reading: this is the part people read slowly.
            VStack(alignment: .leading, spacing: 16) {
                let parts = paragraphs(message.text)
                ForEach(Array(parts.enumerated()), id: \.offset) { index, paragraph in
                    AnswerParagraph(text: paragraph, isLast: index == parts.count - 1)
                        .textStyle(OrbitaraTextStyle(face: .note, weight: .regular, size: 18, lineHeight: 30, tracking: 0))
                        .foregroundStyle(.ink)
                }
            }
            .padding(.leading, 2)
            .textSelection(.enabled)
            let saved = JournalStore.shared.entries.contains { $0.id == "ask:\(message.id.uuidString.lowercased())" }
            // Words, not pills, on the reading's own left edge.
            HStack(spacing: 22) {
                Button { saveReading(message) } label: {
                    Text(saved ? "Saved" : "Save").font(OrbitaraFont.sans(15, .medium))
                        .foregroundStyle(saved ? Color.inkMuted : Color.inkSecondary).frame(minHeight: 48)
                }
                .buttonStyle(.plain)
                .disabled(saved)
                .accessibilityLabel(saved ? "Saved to your journal" : "Save to your journal")
                ShareCardButton(input: ShareCardInput(kind: .reading, name: profile.name,
                    sign: SunSign.name(profile: profile), title: model.category, body: message.text,
                    provenance: message.answer?.basis?.evidence?.prefix(3).map { "\($0.title): \($0.detail)" } ?? []),
                    title: "Share", asWord: true)
                Spacer(minLength: 0)
                if message.answer != nil {
                    Button {
                        guard router.tab == .ask, scenePhase == .active, reportTarget == nil,
                              inputSheet == nil, presentedInput == nil,
                              let target = model.reportTarget(for: message.id) else { return }
                        composing = false; reportTarget = target
                    } label: {
                        // A quiet mark, not a labelled button; the stores expect a way to flag an answer.
                        Label("Report this answer", systemImage: "flag").labelStyle(.iconOnly)
                            .font(.footnote).frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.plain).foregroundStyle(Color.inkMuted.opacity(0.7))
                }
            }
            if let basis = message.answer?.basis {
                DisclosureGroup(basis.personalised == false ? "About this reading" : "The astrology behind this") {
                    AskBasisRows(basis: basis).padding(.top, 8)
                }
                .textStyle(.todayCaption)
                .tint(.gold)
            }
        }
        .foregroundStyle(.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func paragraphs(_ text: String) -> [String] {
        text.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// Everything Ask does when the profile session changes (kept out of `body` so it type-checks).
    private func leaseChanged() async {
            let account = AuthService.shared.accountKey
            let lease = ProfileStore.shared.lease
            showsVoice = false
            showsLibrary = false
            showsPerson = false
            offeredInviteOwner = nil; showsInvite = false; milestoneLine = nil
            recoveryToRemove = nil
            draftToReplace = nil
            model.reset(for: AuthService.shared.accountKey)
            // Open on the topic the reader said matters most to them.
            if model.messages.isEmpty, router.askTopic == nil {
                let goal = RecommendedQuestions.shared.categoryForGoal(goal: profile.coreFocus)
                model.setCategory(AskQuestionBank.shared.tabFor(category: goal.askTab))
            }
            questionDay = Self.localQuestionDay()
            #if DEBUG
            if let key = DebugLaunch.askDemo, let demo: AskDemo.Demo = AskDemo.all[key] ?? AskDemo.reels[key] {
                model.showDemo(question: demo.question, answer: demo.answer, category: demo.category, live: DebugLaunch.live)
            }
            if DebugLaunch.page == "voice" { Task { try? await Task.sleep(for: .seconds(4)); showsVoice = true } }
            // Presentation check (`-orbitaraAskSheet library` or `voice`): opens the real sheet.
            if let sheet = UserDefaults.standard.string(forKey: "orbitaraAskSheet") {
                Task {
                    try? await Task.sleep(for: .seconds(5))
                    if sheet == "library" { showsLibrary = true } else { showsVoice = true }
                }
            }
            #endif
            await model.refreshAccount()
            guard !Task.isCancelled, account == AuthService.shared.accountKey, lease == ProfileStore.shared.lease else { return }
            consumePrefill()
    }

    private func saveReading(_ message: AskMessage) {
        guard let index = model.messages.firstIndex(where: { $0.id == message.id }) else { return }
        let question = model.messages[..<index].last(where: { $0.isUser })?.text ?? "Saved reading"
        do {
            try JournalStore.shared.save(JournalEntry(id: "ask:\(message.id.uuidString.lowercased())",
                content: message.text, mood: .reflective, astrologicalContext: question))
            // Kept an answer: it helped. The shared rules decide whether to ask; StoreKit whether to show.
            let owner = AuthService.shared.accountKey
            Task {
                try? await Task.sleep(for: .seconds(1.8))
                guard router.tab == .ask, scenePhase == .active, owner == AuthService.shared.accountKey,
                      !PurchaseService.shared.checkoutInProgress,
                      EngagementStore.shared.claimReview(owner: owner, trigger: "ask_answer_saved") else { return }
                QuietReviewRequest.request()
            }
        } catch {
            saveError = "Your reading couldn’t be saved on this phone. Please try again."
        }
    }

    private func questionButton(_ text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).textStyle(OrbitaraTextStyle(face: .serif, weight: .medium, size: 21, lineHeight: 26, tracking: 0))
                .foregroundStyle(.ink).multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 16)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!model.canStartQuestion)
        .accessibilityLabel("Ask: \(text)")
    }

    /// The page's title, in the astrologer's voice. Home already says hello; this one asks.
    private var greeting: String {
        let first = profile.name.split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty ? "Go on. Ask it." : "Go on, \(first). Ask it."
    }

    private static func localQuestionDay() -> Int32 {
        Int32(Calendar(identifier: .gregorian).ordinality(of: .day, in: .year, for: .now) ?? 1)
    }

    /// The three questions on the empty page, recorded when the reader leaves, so the next visit
    /// leads with different ones (AskSuggestionMemory).
    private func rememberShownSuggestions() {
        guard model.messages.isEmpty, model.category != "Intimacy" else { return }
        AskSuggestionMemory.remember(Array(suggestions.prefix(3)))
    }

    private var suggestions: [String] {
        let bank = AskQuestionBank.shared
        let person = YourPersonStore.shared.current?.firstName
        // Readable by every adult; asking one is part of Pro (AskModel shows the notice).
        if model.category == "Intimacy" {
            guard profile.isAdult else { return [] }
            guard intimacyAll else { return intimacyFive }
            var seen = Set<String>()
            return (intimacyFive + bank.intimacyShuffled(count: Int32.max)).filter { seen.insert($0).inserted }
        }
        // The topic's whole pool in a new order each visit; it used to turn over once a day, so
        // the same three sat there every time Ask was opened.
        var order = AskShuffle(seed: questionShuffle)
        if let topic = bank.topicForTab(tab: model.category), !topic.isPro || model.isPremium {
            // Recently shown or asked questions go last, so each visit leads with new ones.
            return Array(AskSuggestionMemory.unseenFirst(AskedMemory.shared.unasked(FeaturedQuestions.shared.discovery(topic: topic, personName: person,
                language: questionLanguage, day: 0, count: Int32.max)).shuffled(using: &order)).prefix(3))
        }
        // A routed category outside the four tabs gets Android's round-robin free editions.
        let lists = bank.topics.filter { !$0.isPro && $0.askCategory != "Love" }.shuffled(using: &order).map {
            Array(AskSuggestionMemory.unseenFirst(AskedMemory.shared.unasked(FeaturedQuestions.shared.discovery(topic: $0, personName: person,
                language: questionLanguage, day: 0, count: Int32.max)).shuffled(using: &order)).prefix(3))
        }
        var seen = Set<String>()
        return Array((0..<3).flatMap { index in lists.compactMap { $0.indices.contains(index) ? $0[index] : nil } }
            .filter { seen.insert($0).inserted }.prefix(3))
    }

    private func consumePrefill(replacingDraft: Bool = false) {
        guard !model.isBusy, inputSheet == nil, presentedInput == nil, reportTarget == nil, router.tab == .ask, scenePhase == .active,
              let question = router.askPrefill else { return }
        guard model.canStartQuestion else { router.askSendNow = false; return }
        if let id = router.askDraftID, !replacingDraft,
           !model.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            draftToReplace = id
            return
        }
        showsVoice = false
        if let topic = router.askTopic { model.setCategory(AskQuestionBank.shared.tabFor(category: topic)) }
        let send = router.askSendNow
        model.draft = question
        router.cancelAutomaticSend()
        if send { model.submit(profile: profile) }
    }

    private func presentPersonIfNeeded() {
        guard model.questionAwaitingPerson != nil, reportTarget == nil, router.tab == .ask, scenePhase == .active else { return }
        composing = false
        guard inputSheet == nil, presentedInput == nil else {
            if inputSheet != .person { inputSheet = nil }
            return
        }
        inputSheet = .person
    }

    private func inputDismissed() {
        let previous = presentedInput
        presentedInput = nil
        if previous?.kind == .person, previous?.lease == ProfileStore.shared.lease,
           let requestID = previous?.requestID, requestID == model.personRequestID { model.cancelPersonRequest(expectedRequestID: requestID) }
        presentPersonIfNeeded()
        consumePrefill()
    }
}

private struct AskLibrary: View {
    @State private var session = ProfileStore.shared.lease
    let category: String
    let isPremium: Bool
    let day: Int32
    let questionLanguage: String
    let onPick: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private static let headings: [String: String] = Dictionary(
        QuestionLibrary.shared.sections.compactMap { section in section.questions.first.map { ($0, section.title) } },
        uniquingKeysWith: { first, _ in first })

    private struct QuestionSection: Identifiable {
        let topic: AskQuestionBank.Topic
        let questions: [String]
        var id: String { topic.askCategory }
    }

    private var sections: [QuestionSection] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let words = trimmed.split(whereSeparator: \.isWhitespace).filter { $0.count >= 2 }
        if !trimmed.isEmpty && words.isEmpty { return [] }
        var topics = AskQuestionBank.shared.topics
        if let current = topics.firstIndex(where: { $0.askCategory == category }) {
            let topic = topics.remove(at: current)
            topics.insert(topic, at: 0)
        }
        var limit = words.isEmpty ? Int.max : 40
        var sections: [QuestionSection] = []
        for topic in topics where !topic.isPro || isPremium {
            if limit == 0 { break }
            let questions = FeaturedQuestions.shared.discovery(topic: topic, personName: YourPersonStore.shared.current?.firstName,
                language: questionLanguage, day: day, count: Int32.max)
                .lazy.filter { question in
                    words.allSatisfy { question.range(of: String($0), options: [.caseInsensitive, .diacriticInsensitive]) != nil }
                }.prefix(limit)
            let results = Array(questions)
            guard !results.isEmpty else { continue }
            limit -= results.count
            sections.append(QuestionSection(topic: topic, questions: results))
        }
        return sections
    }

    var body: some View {
        NavigationStack {
            let sections = sections
            List {
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("What do you want to know?")
                            .textStyle(.heroHeadline.size(30, lineHeight: 36))
                            .foregroundStyle(.ink)
                            .accessibilityAddTraits(.isHeader)
                        Text("Start with a question, or search for what’s on your mind.")
                            .textStyle(.todayBody)
                            .foregroundStyle(.inkSecondary)
                    }
                    .padding(.vertical, 20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background { AskLibrarySky().clipped() }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
                if sections.isEmpty {
                    ContentUnavailableView("No matching questions", systemImage: "magnifyingglass",
                        description: Text("Try a shorter search or ask in your own words."))
                        .listRowBackground(Color.clear)
                }
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   let firstSection = sections.first {
                    Button {
                        guard ProfileStore.shared.isCurrent(session) else { dismiss(); return }
                        if let question = AskedMemory.shared.unasked(firstSection.questions).randomElement() {
                            onPick(question, firstSection.topic.askCategory)
                        }
                    } label: {
                        Label("Surprise me", systemImage: "shuffle")
                            .textStyle(.todayBody)
                            .foregroundStyle(.gold)
                            .frame(minHeight: 44)
                    }
                    .accessibilityHint("Picks a question for you to edit before sending")
                    .listRowBackground(Color.card)
                }
                ForEach(sections) { section in
                    Section(section.topic.label) {
                        ForEach(section.questions, id: \.self) { question in
                            // A short heading where a new part of the topic begins, so a long list
                            // can be scanned instead of read.
                            if let heading = Self.headings[question] {
                                Text(heading).textStyle(.editorialTitle.size(24, lineHeight: 30)).foregroundStyle(.ink)
                                    .padding(.top, 18).accessibilityAddTraits(.isHeader)
                            }
                            Button {
                                guard ProfileStore.shared.isCurrent(session) else { dismiss(); return }
                                onPick(question, section.topic.askCategory)
                            } label: {
                                Text(question).textStyle(.todayBody).foregroundStyle(.ink)
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityHint("Fills your Ask draft")
                        }
                    }
                    .listRowBackground(Color.card)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.canvas)
            .searchable(text: $query, prompt: "Search: marriage, job, money, sleep…")
            .navigationTitle("The question library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .tint(.gold)
            .opacity(ProfileStore.shared.isCurrent(session) ? 1 : 0)
            .onChange(of: ProfileStore.shared.lease) { dismiss() }
        }
    }
}

#if DEBUG
/// Fictional conversations for store screenshots. Debug builds only.
enum AskDemo {
    struct Demo { let question: String; let answer: String; let category: String }

    static let all: [String: Demo] = [
        "ex": Demo(
            question: "My ex texted after six months. Should I hear her out?",
            answer: """
            I’d hear her out once. Give yourself time before you make any plans to get back together.

            I’d read your Sagittarius Moon in the 12th as a pull to work through the breakup in private. Venus in your 2nd brings the focus back to what you need to feel valued. After six months, I’d ask her what she wants to do differently and see if she follows through.

            [[ORBITARA_META]]
            {"followUps":["What should I say in my first reply?","How do I know whether anything has changed?","What do I need to feel valued in a relationship?","How do I tell if I want to get back together?"],"basis":{"label":"Western birth chart","evidence":[{"title":"Moon in Sagittarius, 12th house","detail":"Working through feelings in private"},{"title":"Venus in Aquarius, 2nd house","detail":"What helps you feel valued"}]}}
            """,
            category: "Love"),
        "attractive": Demo(
            question: "Am I an attractive person?",
            answer: """
            Yes, and it isn't only your looks.

            With Capricorn rising, people notice your composure first, and that calm reads as magnetic. Your Sagittarius Moon is the surprise underneath: up close you're warmer and funnier than anyone expected.

            Venus in Aquarius makes you most attractive when you're unmistakably yourself, the opinion no one else would say out loud. This month the Sun lights your 10th house, so you're unusually visible. Say yes to the plan you'd normally skip.

            Who have you caught looking lately?
            [[ORBITARA_META]]
            {"followUps":["What do people notice first about me?","Who am I most compatible with?","How can I be more confident?"],"basis":{"label":"Read from your chart and today's sky","evidence":[{"title":"Capricorn rising","detail":"The first impression you give"},{"title":"Venus in Aquarius","detail":"What makes you magnetic"}]}}
            """,
            category: "Love"),
        "future": Demo(
            question: "Who will I be in 10 years?",
            answer: """
            Someone people come to for answers.

            Capricorn Sun and Capricorn rising is a chart built for the long game. The turning point is 2028, when Saturn returns to 26° Aries, where it stood when you were born. That's when the work you're quietly doing now becomes your name.

            Your Sagittarius Moon keeps it from being a desk-bound life: expect travel, teaching or a second home somewhere that feels like freedom. Guard your rest until then.

            What are you building right now?
            [[ORBITARA_META]]
            {"followUps":["What career suits me best?","When will I be financially stable?","Will I move abroad?"],"basis":{"label":"Read from your chart","evidence":[{"title":"Capricorn Sun and rising","detail":"A chart built for the long game"},{"title":"Saturn return, 2028","detail":"Saturn back at 26° Aries"}]}}
            """,
            category: "Future"),
    ]
}
#endif

/// A seeded order, so one visit keeps the same questions while the page redraws.
private struct AskShuffle: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }
    mutating func next() -> UInt64 {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return state
    }
}
