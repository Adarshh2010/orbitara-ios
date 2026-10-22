import OrbitaraCore
import SwiftUI

struct AskView: View {
    let profile: UserProfile
    @Environment(AppRouter.self) private var router
    @State private var model = AskModel()
    @State private var suggestions: [String] = []
    @State private var showsLibrary = false
    @State private var showsLogin = false
    @State private var paywall: PaywallView.Reason?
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
                        showsLibrary = true
                    } label: {
                        Image(systemName: "books.vertical")
                    }
                    .accessibilityLabel("Every question")
                }
            }
            .sheet(isPresented: $showsLibrary) {
                AskLibrary(category: model.category, isPremium: model.isPremium) { question, category in
                    model.setCategory(category)
                    showsLibrary = false
                    model.submit(profile: profile, question: question)
                }
            }
            .sheet(item: $paywall) { PaywallView(reason: $0) }
            .fullScreenCover(isPresented: $showsLogin) {
                AuthView(isSignup: false, onBack: { showsLogin = false }, onSuccess: { showsLogin = false },
                         onNeedsProfile: {
                             showsLogin = false
                             ProfileStore.shared.clear()
                             OnboardingDraft.clear()
                         })
            }
            .task(id: AuthService.shared.accountKey) {
                model.reset(for: AuthService.shared.accountKey)
                // Open on the topic the reader said matters most to them.
                if model.messages.isEmpty, router.askTopic == nil {
                    let goal = RecommendedQuestions.shared.categoryForGoal(goal: profile.coreFocus)
                    model.setCategory(AskQuestionBank.shared.tabFor(category: goal.askTab))
                }
                shuffle()
                await model.refreshAccount()
                consumePrefill()
            }
            .onChange(of: router.askPrefill) { consumePrefill() }
            .onChange(of: model.category) { shuffle() }
        }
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
                                        Text(topic).textStyle(.heroHeadline.size(20, lineHeight: 26))
                                        if topic == "Intimacy" { Text("PRO").textStyle(.todayCaption).foregroundStyle(.gold) }
                                    }
                                    Rectangle().fill(model.category == topic ? Color.gold : .clear)
                                        .frame(width: 24, height: 2)
                                }
                                .foregroundStyle(model.category == topic ? .ink : .inkMuted)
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
                    withAnimation(.easeOut(duration: 0.3)) { strip.scrollTo(topic, anchor: .center) }
                }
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
                            ProgressView().tint(.gold)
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
            Text(greeting).textStyle(.heroHeadline.size(34, lineHeight: 40)).foregroundStyle(.ink)
            Text("Ask about love, work, money or timing — or what to text back, what to decide, what to do next. Every answer is read from your own chart.")
                .textStyle(.todayBody).foregroundStyle(.inkSecondary)
            VStack(spacing: 0) {
                Hairline()
                ForEach(suggestions, id: \.self) { question in
                    questionButton(question) { model.submit(profile: profile, question: question) }
                    Hairline()
                }
            }
            HStack(spacing: 28) {
                heroLink("Surprise me", action: surpriseMe)
                heroLink("Every question") { showsLibrary = true }
            }
        }
    }

    /// The composer, as Messages draws one: a rounded field on the bar's material, and a send
    /// button that only lights up when there is something to send.
    private var composer: some View {
        VStack(spacing: 8) {
            if model.isPremium {
                Toggle("Deep reading", isOn: $model.deepAnalysis)
                    .textStyle(.todayCaption).tint(.gold)
                    .disabled(model.isLoading)
                    .padding(.horizontal, 6)
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Ask anything…", text: $model.draft, axis: .vertical)
                    .lineLimit(1 ... 5)
                    .textStyle(.todayBody)
                    .focused($composing)
                    .submitLabel(.send)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Color.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.hairline, lineWidth: 0.8))
                    .accessibilityLabel("Your question")
                let empty = model.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                Button {
                    composing = false
                    model.submit(profile: profile)
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(empty || model.isLoading ? Color.inkMuted : Color.gold)
                        .contentTransition(.symbolEffect(.replace))
                }
                .accessibilityLabel("Send question")
                .disabled(model.isLoading || empty)
                .sensoryFeedback(.impact(weight: .light), trigger: model.messages.count)
            }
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

    /// A plain gold link in the serif italic, in place of a pill (Android: HeroLink).
    private func heroLink(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .textStyle(.ritual.size(19, lineHeight: 24))
                .foregroundStyle(.gold)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .disabled(model.isLoading)
    }

    /// Asks one question from this topic's bank, or from any free topic when this one is Pro.
    private func surpriseMe() {
        let bank = AskQuestionBank.shared
        let current = bank.topicForTab(tab: model.category).flatMap { $0.isPro && !model.isPremium ? nil : $0 }
        guard let topic = current ?? bank.topics.filter({ !$0.isPro }).randomElement(),
              let question = bank.shuffled(topic: topic, personName: nil, count: 1).first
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
        guard let topic = AskQuestionBank.shared.topicForTab(tab: model.category) else { return }
        suggestions = AskQuestionBank.shared.shuffled(topic: topic, personName: nil, count: 3)
    }

    private func consumePrefill() {
        guard !model.isLoading, let question = router.askPrefill else { return }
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

    var body: some View {
        NavigationStack {
            List {
                ForEach(AskQuestionBank.shared.topics, id: \.askCategory) { topic in
                    if !topic.isPro || isPremium {
                        Section(topic.label) {
                            ForEach(AskQuestionBank.shared.questions(topic: topic, personName: nil)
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
