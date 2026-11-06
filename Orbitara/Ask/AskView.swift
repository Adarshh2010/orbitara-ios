import OrbitaraCore
import SwiftUI

struct AskView: View {
    let profile: UserProfile
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var model = AskModel(measure: { measurement in
        switch measurement {
        case .started(let owner, let category, let length):
            Telemetry.shared.record(.reading(.ask, completed: false), owner: owner)
            Telemetry.shared.record(.question(category: category, length: length), owner: owner)
        case .completed(let owner, let milliseconds):
            Telemetry.shared.record(.reading(.ask, completed: true), owner: owner)
            Telemetry.shared.record(.answer(milliseconds: milliseconds), owner: owner)
        }
    })
    @AppStorage(ReadingPreferences.key) private var questionLanguage = ReadingPreferences.language
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var suggestions: [String] = []
    @State private var showsLibrary = false
    @State private var libraryInsertsDraft = false
    @State private var showsVoice = false
    @State private var showsPerson = false
    @State private var saveError: String?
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
            .navigationTitle("Ask")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if let available = model.questionsAvailable {
                        Text(available == 1 ? "1 question" : "\(available) questions")
                            .textStyle(.todayCaption)
                            .foregroundStyle(.inkSecondary)
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        libraryInsertsDraft = false
                        showsLibrary = true
                    } label: {
                        Image(systemName: "books.vertical")
                    }
                    .accessibilityLabel("See all questions")
                    .disabled(model.isLoading)
                }
            }
            .sheet(isPresented: $showsLibrary) {
                AskLibrary(category: model.category, isPremium: model.isPremium) { question, category in
                    model.setCategory(category)
                    showsLibrary = false
                    if libraryInsertsDraft { model.draft = question; composing = true }
                    else { model.submit(profile: profile, question: question) }
                }
            }
            .sheet(isPresented: $showsVoice) {
                // The sheet keeps its own account and only hands words back for it.
                VoiceInputSheet { words in
                    guard !model.isLoading else { return }
                    model.draft = words
                    composing = true
                }
            }
            .alert("Couldn’t save reading", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
                Button("OK", role: .cancel) { saveError = nil }
            } message: { Text(saveError ?? "Please try again.") }
            .sheet(isPresented: $showsQuestions) { QuestionStoreView() }
            .sheet(isPresented: $showsPerson) { PersonEditor() }
            .sheet(item: $paywall) { PaywallView(reason: $0) }
            .sheet(isPresented: $showsInvite, onDismiss: {
                if offeredInviteOwner == AuthService.shared.accountKey, router.tab == .ask,
                   scenePhase == .active, !InvitationStore.shared.shareCounter.shared { InvitationStore.shared.dismissed(.invite) }
                offeredInviteOwner = nil
            }) {
                NavigationStack {
                    InviteView(profile: profile, hostTab: .ask)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Not now") { showsInvite = false } } }
                }
            }
            .fullScreenCover(isPresented: $showsLogin) {
                AuthView(isSignup: false, onBack: { showsLogin = false }, onSuccess: { showsLogin = false },
                         onNeedsProfile: {
                             showsLogin = false
                         })
            }
            .task(id: AuthService.shared.accountKey) {
                let account = AuthService.shared.accountKey
                showsVoice = false
                showsLibrary = false
                showsPerson = false
                offeredInviteOwner = nil; showsInvite = false; milestoneLine = nil
                model.reset(for: AuthService.shared.accountKey)
                // Open on the topic the reader said matters most to them.
                if model.messages.isEmpty, router.askTopic == nil {
                    let goal = RecommendedQuestions.shared.categoryForGoal(goal: profile.coreFocus)
                    model.setCategory(AskQuestionBank.shared.tabFor(category: goal.askTab))
                }
                shuffle()
                #if DEBUG
                if let demo = DebugLaunch.askDemo.flatMap({ AskDemo.all[$0] ?? AskDemo.reels[$0] }) {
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
                guard !Task.isCancelled, account == AuthService.shared.accountKey else { return }
                consumePrefill()
            }
            .onChange(of: router.askPrefill) { consumePrefill() }
            .onChange(of: model.category) { shuffle() }
            .onChange(of: questionLanguage) { shuffle() }
            .onChange(of: model.isPremium) { shuffle() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in shuffle() }
            .onChange(of: YourPersonStore.shared.current) { shuffle() }
            .onChange(of: router.tab) { _, tab in
                if tab != .ask { offeredInviteOwner = nil; showsInvite = false; milestoneLine = nil; showsVoice = false; showsLibrary = false; showsPerson = false; composing = false }
            }
            .onChange(of: scenePhase) {
                if scenePhase != .active { offeredInviteOwner = nil; showsInvite = false; milestoneLine = nil }
                else { shuffle() }
            }
            .task(id: model.completedReading) {
                guard let completed = model.completedReading,
                      let moment = EngagementStore.shared.recordReading(owner: completed.owner, requestID: completed.requestID) else { return }
                guard router.tab == .ask, scenePhase == .active else { return }
                milestoneLine = moment.line
                guard moment.invite else { return }
                do { try await Task.sleep(for: .seconds(1.8)) } catch { return }
                guard !Task.isCancelled, model.completedReading == completed, completed.owner == AuthService.shared.accountKey,
                      router.tab == .ask, scenePhase == .active, !model.isLoading, !composing,
                      !showsLibrary, !showsVoice, !showsPerson, !showsLogin, !showsQuestions, !showsInvite, paywall == nil,
                      saveError == nil, presentationSurface.available, !PurchaseService.shared.checkoutInProgress,
                      InvitationStore.shared.claimHighPoint() else { return }
                offeredInviteOwner = completed.owner; showsInvite = true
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

    private var topics: some View {
        VStack(spacing: 0) {
            ScrollViewReader { strip in
                ScrollView(.horizontal) {
                    HStack(spacing: 24) {
                        ForEach(AskQuestionBank.shared.askTabs, id: \.self) { topic in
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
                            .disabled(model.isLoading)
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
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { strip.scrollTo(topic, anchor: .center) }
                }
            }
            if let person = YourPersonStore.shared.current {
                Button { showsPerson = true } label: {
                    Text("with \(person.firstName)").textStyle(.ritual.size(16, lineHeight: 22))
                        .foregroundStyle(.gold).frame(minHeight: 44)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 24)
                .disabled(model.isLoading)
                .accessibilityLabel("Your person: \(person.name). Change your person")
            }
            Hairline()
        }
    }

    private var conversation: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    if model.messages.isEmpty { emptyState }
                    ForEach(model.messages) { message in messageView(message) }
                    if model.isLoading {
                        HStack(spacing: 12) {
                            AskOrbitLoader()
                            Text("Reading your chart…").textStyle(.todayBody).foregroundStyle(.inkSecondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if let notice = model.notice {
                        noticeCard(notice)
                    }
                    if !model.isLoading {
                        ForEach(model.followUps, id: \.self) { question in
                            questionButton(question) { model.submit(profile: profile, question: question) }
                        }
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(24)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: model.messages.count) { scroll.scrollTo("bottom", anchor: .bottom) }
            .onChange(of: model.isLoading) { scroll.scrollTo("bottom", anchor: .bottom) }
        }
    }

    /// Android's SystemNoticeCard: the orbit mark, a serif title, the line, and one action.
    private func noticeCard(_ notice: AskNotice) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "circle.circle")
                    .font(.system(size: 16))
                    .foregroundStyle(notice.kind == .allowance || notice.kind == .signIn ? Color.gold : Color.inkMuted)
                Text(notice.title)
                    .textStyle(OrbitaraTextStyle(face: .serif, weight: .medium, size: 19, lineHeight: 24, tracking: 0))
                    .foregroundStyle(.ink)
            }
            Text(notice.text)
                .textStyle(.bodyMedium.size(14.5, lineHeight: 21))
                .foregroundStyle(.inkSecondary)
                .padding(.top, 8)
            switch notice.kind {
            case .retry:
                SecondaryPill(title: "Try again", action: model.retry)
                    .disabled(model.isLoading)
                    .padding(.top, 16)
            case .signIn:
                SecondaryPill(title: "Log In") { showsLogin = true }
                    .padding(.top, 16)
            case .allowance:
                PrimaryPill(notice.title == "You're out of questions" ? "Get Pro" : "See what's included") {
                    paywall = notice.title == "You're out of questions" ? .questions : model.category == "Intimacy" ? .intimacy : .deepReading
                }
                .padding(.top, 16)
                if notice.title == "You're out of questions", !model.isPremium {
                    SecondaryPill(title: "Buy a question pack") { showsQuestions = true }.padding(.top, 10)
                }
            case .configuration:
                EmptyView()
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
            if model.category == "Love", YourPersonStore.shared.current == nil {
                Text("Someone specific?").textStyle(.heroHeadline.size(32, lineHeight: 38)).foregroundStyle(.ink)
                Text("Add their name and birthday once. Every love question then reads the two of you together: where you click, where you clash, and when it gets easier.")
                    .textStyle(.todayBody.size(15, lineHeight: 22)).foregroundStyle(.inkSecondary)
                PrimaryPill("Add someone") { composing = false; showsPerson = true }
                Text("Or, just you").textStyle(.ritual.size(19, lineHeight: 24)).foregroundStyle(.inkMuted)
            } else {
                Text(greeting).textStyle(.heroHeadline.size(34, lineHeight: 40)).foregroundStyle(.ink)
                Text("Ask about love, work, money or timing — or what to text back, what to decide, what to do next. Every answer is read from your own chart.")
                    .textStyle(.todayBody).foregroundStyle(.inkSecondary)
            }
            VStack(spacing: 0) {
                Hairline()
                ForEach(suggestions, id: \.self) { question in
                    questionButton(question) { model.submit(profile: profile, question: question) }
                    Hairline()
                }
            }
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) { discoveryLinks }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 28) { discoveryLinks }
                    VStack(alignment: .leading, spacing: 4) { discoveryLinks }
                }
            }
        }
    }

    /// Android's capsule: ideas, words, then voice for an empty draft or Send for written words.
    private var composer: some View {
        VStack(spacing: 8) {
            if model.isPremium {
                Toggle("Deep reading", isOn: $model.deepAnalysis)
                    .textStyle(.todayCaption).tint(.gold)
                    .disabled(model.isLoading)
                    .padding(.horizontal, 6)
            }
            HStack(alignment: .bottom, spacing: 8) {
                Button {
                    composing = false
                    libraryInsertsDraft = true
                    showsLibrary = true
                } label: {
                    Image(systemName: "safari").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Question ideas")
                .disabled(model.isLoading)
                TextField("Ask about love, work, timing…", text: $model.draft, axis: .vertical)
                    .lineLimit(1 ... 5)
                    .textStyle(.todayBody)
                    .focused($composing)
                    .submitLabel(.send)
                    .onSubmit { composing = false; model.submit(profile: profile) }
                    .padding(.vertical, 9)
                    .accessibilityLabel("Your question")
                let empty = model.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                Button {
                    composing = false
                    if empty {
                        showsVoice = true
                    } else { model.submit(profile: profile) }
                } label: {
                    Image(systemName: empty ? "mic" : "arrow.up.circle.fill")
                        .font(.system(size: empty ? 20 : 32))
                        .foregroundStyle(model.isLoading ? Color.inkMuted : Color.gold)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(empty ? "Ask with your voice" : "Send question")
                .disabled(model.isLoading)
                .sensoryFeedback(.impact(weight: .light), trigger: model.messages.count)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(composing ? Color.gold.opacity(0.7) : Color.hairline, lineWidth: 0.8))
        }
        .foregroundStyle(.ink)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func messageView(_ message: AskMessage) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow(message.isUser ? "You" : "Orbitara")
            Text(.init(message.text)).textStyle(.todayBody).textSelection(.enabled)
            if !message.isUser {
                let saved = JournalStore.shared.entries.contains { $0.id == "ask:\(message.id.uuidString.lowercased())" }
                HStack {
                    Button { saveReading(message) } label: {
                        Label(saved ? "Saved to Journal" : "Save to Journal", systemImage: saved ? "checkmark" : "bookmark")
                            .frame(minHeight: 44)
                    }
                    .disabled(saved)
                    Spacer()
                    ShareCardButton(input: ShareCardInput(kind: .reading, name: profile.name,
                        sign: SunSign.name(month: profile.birthMonth, day: profile.birthDay), title: model.category, body: message.text,
                        provenance: message.answer?.basis?.evidence?.prefix(3).map { "\($0.title): \($0.detail)" } ?? []), title: "Share reading", iconOnly: true)
                }
                .font(.subheadline).tint(.gold)
            }
            if let basis = message.answer?.basis {
                DisclosureGroup("What this reading draws on") {
                    VStack(alignment: .leading, spacing: 10) {
                        if let label = basis.label { Text(label).bold() }
                        ForEach(Array((basis.evidence ?? []).enumerated()), id: \.offset) { _, item in
                            Text("\(item.title): \(item.detail)")
                        }
                        if let limitation = basis.limitation, !limitation.isEmpty { Text(limitation) }
                    }
                    .textStyle(.todayCaption).padding(.top, 8)
                }
                .tint(.gold)
            }
        }
        .foregroundStyle(.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(message.isUser ? Color.cardInset : Color.card, in: RoundedRectangle(cornerRadius: 20))
        .padding(.leading, message.isUser ? 28 : 0)
        .padding(.trailing, message.isUser ? 0 : 12)
    }

    private func saveReading(_ message: AskMessage) {
        guard let index = model.messages.firstIndex(where: { $0.id == message.id }) else { return }
        let question = model.messages[..<index].last(where: { $0.isUser })?.text ?? "Saved reading"
        do {
            try JournalStore.shared.save(JournalEntry(id: "ask:\(message.id.uuidString.lowercased())",
                content: message.text, mood: .reflective, astrologicalContext: question))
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
        .disabled(model.isLoading)
        .accessibilityLabel("Ask: \(text)")
    }

    @ViewBuilder
    private var discoveryLinks: some View {
        heroLink("See all questions", symbol: "chevron.down") {
            composing = false
            libraryInsertsDraft = false
            showsLibrary = true
        }
        heroLink("Surprise me", action: surpriseMe)
    }

    /// Plain links that can stack at larger text sizes, with a full native touch target.
    private func heroLink(_ title: String, symbol: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title).textStyle(.ritual.size(19, lineHeight: 24))
                if let symbol { Image(systemName: symbol).font(.system(size: 13)).accessibilityHidden(true) }
            }
            .foregroundStyle(.gold)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.isLoading)
    }

    /// Asks one question from this topic's bank, or from any free topic when this one is Pro.
    private func surpriseMe() {
        let bank = AskQuestionBank.shared
        let current = bank.topicForTab(tab: model.category).flatMap { $0.isPro && !model.isPremium ? nil : $0 }
        guard let topic = current ?? bank.topics.filter({ !$0.isPro }).randomElement(),
              let question = FeaturedQuestions.shared.discovery(topic: topic, personName: YourPersonStore.shared.current?.firstName,
                language: questionLanguage, day: Int32(Calendar(identifier: .gregorian).ordinality(of: .day, in: .year, for: .now) ?? 1), count: Int32.max).randomElement()
        else { return }
        model.setCategory(topic.askCategory)
        model.submit(profile: profile, question: question)
    }

    private var greeting: String {
        let prefix = switch Calendar.current.component(.hour, from: .now) {
        case 5 ... 11: "Good morning"
        case 12 ... 16: "Good afternoon"
        case 17 ... 21: "Good evening"
        default: "Still up"
        }
        let first = profile.name.split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty ? "\(prefix)." : "\(prefix), \(first)."
    }

    private func shuffle() {
        let bank = AskQuestionBank.shared
        let day = Int32(Calendar(identifier: .gregorian).ordinality(of: .day, in: .year, for: .now) ?? 1)
        let person = YourPersonStore.shared.current?.firstName
        if let topic = bank.topicForTab(tab: model.category), !topic.isPro || model.isPremium {
            suggestions = FeaturedQuestions.shared.discovery(topic: topic, personName: person,
                language: questionLanguage, day: day, count: 5)
        } else {
            // A routed category outside the four tabs gets Android's round-robin free editions.
            let lists = bank.topics.filter { !$0.isPro && $0.askCategory != "Love" }.shuffled().map {
                FeaturedQuestions.shared.discovery(topic: $0, personName: person,
                    language: questionLanguage, day: day, count: 3)
            }
            var seen = Set<String>()
            suggestions = Array((0..<3).flatMap { index in lists.compactMap { $0.indices.contains(index) ? $0[index] : nil } }
                .filter { seen.insert($0).inserted }.prefix(5))
        }
    }

    private func consumePrefill() {
        guard !model.isLoading, let question = router.askPrefill else { return }
        showsVoice = false
        if let topic = router.askTopic { model.setCategory(AskQuestionBank.shared.tabFor(category: topic)) }
        let send = router.askSendNow
        model.draft = question
        router.askPrefill = nil
        router.askSendNow = false
        router.askTopic = nil
        if send { model.submit(profile: profile) }
    }
}

private struct AskLibrary: View {
    @State var category: String
    let isPremium: Bool
    let onPick: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @AppStorage(ReadingPreferences.key) private var questionLanguage = ReadingPreferences.language

    private var day: Int32 { Int32(Calendar(identifier: .gregorian).ordinality(of: .day, in: .year, for: .now) ?? 1) }

    var body: some View {
        NavigationStack {
            List {
                ForEach(AskQuestionBank.shared.topics, id: \.askCategory) { topic in
                    if !topic.isPro || isPremium {
                        Section(topic.label) {
                            ForEach(FeaturedQuestions.shared.discovery(topic: topic, personName: YourPersonStore.shared.current?.firstName,
                                language: questionLanguage, day: day, count: Int32.max)
                                .filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) }, id: \.self) { question in
                                    Button(question) { onPick(question, topic.askCategory) }.foregroundStyle(.ink)
                                }
                        }
                    }
                }
                .listRowBackground(Color.card)
            }
            .scrollContentBackground(.hidden)
            .background(Color.canvas)
            .searchable(text: $query, prompt: "Search: marriage, job, money, sleep…")
            .navigationTitle("The question library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .tint(.gold)
        }
    }
}

#if DEBUG
/// Sample conversations for store screenshots, written as Orbitara answers for the sample reader
/// (Capricorn Sun, Sagittarius Moon, Capricorn rising). Debug builds only.
enum AskDemo {
    struct Demo { let question: String; let answer: String; let category: String }

    static let all: [String: Demo] = [
        "ex": Demo(
            question: "Does my ex still think about me?",
            answer: """
            Yes. And more than they let on.

            Your Venus sits in Aquarius in your 2nd house: you love in a way people don't forget, honest and a little unreachable. Your Moon in Sagittarius, in the hidden 12th, means the feeling you left behind runs deeper than either of you said out loud. That is the part they replay.

            Right now Saturn is crossing your 4th house, the house of what stays with us. It brings old bonds back to mind, theirs included. They have started a message more than once. Pride, not indifference, is keeping them quiet.

            The real question is whether you want the door open. If you do, keep it short and warm. If you would rather close it, this season lets you do that with grace.
            [[ORBITARA_META]]
            {"followUps":["Will we get back together?","Should I message them first?","When will I meet someone new?"],"basis":{"label":"Read from your chart and today's sky","evidence":[{"title":"Venus in Aquarius, 2nd house","detail":"How you love and are remembered"},{"title":"Saturn crossing your 4th house","detail":"Old bonds coming back to mind"}]}}
            """,
            category: "Love"),
        "attractive": Demo(
            question: "Am I an attractive person?",
            answer: """
            Yes, and it isn't only your looks.

            With Capricorn rising, people notice your composure first. You look like someone who has their life together, and that calm is magnetic. Your Sagittarius Moon is the surprise underneath: once someone gets close, you're warmer, funnier and braver than they expected.

            Venus in Aquarius makes you most attractive when you're unmistakably yourself: the opinion no one else would say, the thing you love a little too much. That is what people remember.

            This month the Sun lights your 10th house, so you are unusually visible. Wear what you feel best in and say yes to the plan you would normally skip.
            [[ORBITARA_META]]
            {"followUps":["What do people notice first about me?","Who am I most compatible with?","How can I be more confident?"],"basis":{"label":"Read from your chart and today's sky","evidence":[{"title":"Capricorn rising","detail":"The first impression you give"},{"title":"Venus in Aquarius","detail":"What makes you magnetic"}]}}
            """,
            category: "Love"),
        "future": Demo(
            question: "Who will I be in 10 years?",
            answer: """
            Someone people come to for answers.

            Capricorn Sun and Capricorn rising is a chart built for the long game. The turning point comes in 2028, when Saturn returns to 26° Aries, where it stood when you were born. That is when the work you are quietly doing now becomes your name.

            Your Sagittarius Moon means it won't be a desk-bound life. Expect travel, teaching or a second home somewhere that feels like freedom.

            One thing to protect between now and then: rest. Your chart wins by staying in the race, not by sprinting.
            [[ORBITARA_META]]
            {"followUps":["What career suits me best?","When will I be financially stable?","Will I move abroad?"],"basis":{"label":"Read from your chart","evidence":[{"title":"Capricorn Sun and rising","detail":"A chart built for the long game"},{"title":"Saturn return, 2028","detail":"Saturn back at 26° Aries"}]}}
            """,
            category: "Future"),
    ]
}
#endif
