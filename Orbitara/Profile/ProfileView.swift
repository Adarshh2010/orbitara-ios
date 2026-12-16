import OrbitaraCore
import StoreKit
import SwiftUI
import UIKit
import UserNotifications

/// Profile (Android: ui/profile/ProfileScreen.kt), laid out like iOS Settings: a large title, the
/// reader at the top with their big three, their wheel, then grouped rows for the account, the
/// library, the chart's details, preferences and support, with log out and delete at the end.
struct ProfileView: View {
    let profile: UserProfile

    @Environment(AppRouter.self) private var router
    @Environment(Appearance.self) private var appearance
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(ReadingPreferences.key) private var askLanguage = ReadingPreferences.language
    @State private var chartModel = ChartPageModel.live()
    private var chart: CastChart? { chartModel.current(for: profile).map(CastChart.init) }
    @State private var showsLogin = false
    @State private var confirmsLogOut = false
    @State private var logoutError: String?
    @State private var showsDelete = false
    @State private var notificationSummary = ""
    @State private var showsPaywall = false
    @State private var showsQuestions = false
    @State private var managesSubscription = false
    @State private var membershipOperation: UUID?
    @State private var membershipMessage: String?
    @State private var path: [Route] = []
    @State private var showsPortraits = false
    @State private var chartReader: ChartReaderRoute?
    private enum Route: String, Hashable {
        case edit, birthChart, invite, studio, natal, year2027, compatibilityReports, person
        case savedReports, usage, streak, live, language, notifications, admin, questions
    }

    private var auth: AuthService { .shared }
    private var account: AccountPresentation { .shared }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Text("Profile")
                    .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 38, lineHeight: 44, tracking: -0.3))
                    .foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 4, bottom: 0, trailing: 4))
                Section {
                    header
                    NavigationLink("Edit profile", value: Route.edit)
                    if !bigThree.isEmpty {
                        ProfileBigThree(placements: bigThree) { router.askDraft($0) }
                            .padding(.vertical, 4)
                    }
                }
                .listRowBackground(Color.card)

                Section {
                    ProfileMembershipCard(isPro: account.isPremium, coupon: account.isPremium ? nil : CouponStore.shared.entry) {
                        if account.isPremium { performMembershipAction(.manage) } else {
                            CouponStore.shared.noteTap(CouponStore.shared.entry, source: "profile")
                            showsPaywall = true
                        }
                    }
                    .disabled(membershipOperation != nil)
                }
                .listRowBackground(Color.card)

                if let chart {
                    Section {
                        NavigationLink(value: Route.birthChart) {
                            NatalWheel(bodies: chart.bodies, aspects: chart.aspects, ascendant: chart.ascendant)
                                .aspectRatio(1, contentMode: .fit)
                                .padding(.vertical, 8)
                                .accessibilityLabel("Your birth chart. Opens the full chart.")
                        }
                        if let note = chart.birthNote {
                            Text(note)
                                .textStyle(.todayCaption)
                                .foregroundStyle(.inkSecondary)
                        }
                        if let story = chartModel.current(for: profile)?.story {
                            ChartReadingActions(minutes: story.minutes, ownsChart: account.natalChartUnlocked,
                                onRead: { chartReader = .story }, onFullChart: { chartReader = .studio(.poster) })
                        }
                    } header: {
                        Text("Your birth chart")
                    }
                    .listRowBackground(Color.card)
                }

                Section("Account") {
                    if auth.isSignedIn {
                        Button { showsQuestions = true } label: {
                            LabeledContent {
                                Text(account.questionsAvailable.map { $0 == 1 ? "1 left" : "\($0) left" } ?? "—")
                            } label: {
                                Label("Questions", systemImage: "bubble.left")
                            }
                        }
                        .accessibilityHint("View your balance, daily allowance and question packs")
                        Button { performMembershipAction(.restore) } label: {
                            LabeledContent {
                                if membershipOperation != nil { ProgressView().accessibilityLabel("Checking purchases") }
                            } label: {
                                Label("Restore purchases", systemImage: "arrow.clockwise")
                            }
                        }
                        .disabled(membershipOperation != nil || PurchaseService.shared.checkoutInProgress)
                        if let email = auth.email, !email.isEmpty {
                            LabeledContent {
                                Text(email).lineLimit(1).truncationMode(.middle)
                            } label: {
                                Label("Signed in as", systemImage: "envelope")
                            }
                        }
                    } else {
                        Button {
                            showsLogin = true
                        } label: {
                            Label("Log in", systemImage: "person.crop.circle")
                                .foregroundStyle(.gold)
                        }
                    }
                }
                .listRowBackground(Color.card)

                Section {
                    NavigationLink(value: Route.invite) { Label("Invite a friend", systemImage: "person.badge.plus") }
                }.listRowBackground(Color.card)

                Section("Library") {
                    if auth.isSignedIn {
                        NavigationLink(value: Route.savedReports) {
                            Label("Saved reports", systemImage: "books.vertical")
                        }
                    }
                    NavigationLink(value: Route.studio) {
                        Label("Chart print studio", systemImage: "printer")
                    }
                    NavigationLink(value: Route.natal) {
                        Label("Your Birth Chart reading", systemImage: "sun.max")
                    }
                    NavigationLink(value: Route.year2027) {
                        Label("Your 2027", systemImage: "calendar")
                    }
                    NavigationLink(value: Route.compatibilityReports) {
                        Label("Compatibility reports", systemImage: "doc.text")
                    }
                    NavigationLink(value: Route.person) {
                        LabeledContent {
                            Text(YourPersonStore.shared.current?.firstName ?? "Add")
                        } label: {
                            Label("My person", systemImage: "person.2")
                        }
                    }
                    Button {
                        router.tab = .journal
                    } label: {
                        LabeledContent {
                            let written = JournalStore.shared.entries.count
                            Text(written == 0 ? "" : String(written))
                        } label: {
                            Label("Journal", systemImage: "book.closed")
                        }
                    }
                }
                .listRowBackground(Color.card)

                Section {
                    NavigationLink(value: Route.usage) { Label("Usage and diagnostics", systemImage: "chart.bar") }
                }.listRowBackground(Color.card)

                Section("Days in tune") {
                    NavigationLink(value: Route.streak) {
                        LabeledContent {
                            Text(StreakPresentation.current == 1 ? "1 day" : "\(StreakPresentation.current) days")
                        } label: {
                            Label("Current streak", systemImage: "flame")
                        }
                    }
                    LabeledContent {
                        Text(StreakPresentation.longest == 1 ? "1 day" : "\(StreakPresentation.longest) days")
                    } label: {
                        Label("Longest streak", systemImage: "trophy")
                    }
                }
                .listRowBackground(Color.card)

                Section {
                    detail("Date of birth", "calendar", birthDateText)
                    detail("Birth time", "clock", birthTimeText)
                    detail("Birth place", "mappin.and.ellipse", profile.birthPlace.isEmpty ? nil : profile.birthPlace)
                } header: {
                    Text("Your chart")
                } footer: {
                    if missingDetails.isEmpty {
                        Text("Birth details are locked to keep your chart exact.")
                    }
                }
                .listRowBackground(Color.card)

                Section("Preferences") {
                    NavigationLink(value: Route.live) { Label("Live Activities", systemImage: "livephoto") }
                    NavigationLink(value: Route.language) {
                        LabeledContent {
                            Text(askLanguage)
                        } label: {
                            Label("Ask language", systemImage: "character.bubble")
                        }
                    }
                    NavigationLink(value: Route.notifications) {
                        LabeledContent {
                            Text(notificationSummary)
                        } label: {
                            Label("Daily notifications", systemImage: "bell")
                        }
                    }
                    Toggle(isOn: Binding(get: { appearance.isDark }, set: { appearance.set(dark: $0) })) {
                        Label("Dark mode", systemImage: "moon")
                    }
                    .sensoryFeedback(.selection, trigger: appearance.isDark)
                }
                .listRowBackground(Color.card)

                Section("Support") {
                    Button {
                        if let url = URL(string: "mailto:support@myorbitara.app") { openURL(url) }
                    } label: {
                        Label("Help", systemImage: "questionmark.circle")
                    }
                    Button {
                        if let url = ReviewListing.url(Bundle.main.object(forInfoDictionaryKey: "OrbitaraAppStoreURL") as? String) { openURL(url) }
                    } label: {
                        Label("Rate Orbitara", systemImage: "star")
                    }
                    .disabled(ReviewListing.url(Bundle.main.object(forInfoDictionaryKey: "OrbitaraAppStoreURL") as? String) == nil)
                    .accessibilityHint("Opens Orbitara's App Store review page when available")
                    Link(destination: URL(string: "https://myorbitara.app/terms.html")!) {
                        Label("Terms of use", systemImage: "doc.text")
                    }
                    Link(destination: URL(string: "https://myorbitara.app/privacy.html")!) {
                        Label("Privacy policy", systemImage: "hand.raised")
                    }
                }
                .listRowBackground(Color.card)

                if AdminAccess.allowed {
                    Section("Developer") {
                        NavigationLink(value: Route.admin) {
                            Label("Developer tools", systemImage: "wrench.and.screwdriver")
                        }
                        if AdminPreviewStore.shared.isActive {
                            Text("Local presentation preview is active.").textStyle(.todayCaption)
                            Button("Stop local preview") { AdminPreviewStore.shared.reset() }
                        }
                    }
                    .listRowBackground(Color.card)
                }

                if auth.isSignedIn {
                    Section {
                        Button("Log out") { confirmsLogOut = true }
                            .foregroundStyle(.ink)
                        Button("Delete account", role: .destructive) { showsDelete = true }
                    }
                    .listRowBackground(Color.card)
                }

                Section {
                    PageEnd(line: "Orbitara \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
                        .padding(.vertical, 12)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .foregroundStyle(.ink)
            .tint(.gold)
            .background {
                ZStack {
                    Color.canvas
                    EngravedSky(plate: SkyRotation.forSlot("profile"), placement: .headerEnd, intensity: 0.2)
                }
                .ignoresSafeArea()
            }
            .navigationTitle("Profile")
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                destination(route).appliesNavigationInset()
            }
            #if DEBUG
            .task {
                guard let page = UserDefaults.standard.string(forKey: "orbitaraProfilePage"),
                      ["edit", "streak", "language", "notifications", "usage", "live", "invite", "studio", "questions"].contains(page),
                      let route = Route(rawValue: page) else { return }
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                path = [route]
            }
            #endif
            .task { consumeInvite() }
            .onChange(of: router.inviteRequested) { consumeInvite() }
            .task(id: ChartProfileKey(profile: profile)) { await chartModel.load(profile) }
            .task(id: auth.accountKey) {
                AccountPresentation.shared.reset(for: auth.accountKey)
                await AccountPresentation.shared.refresh()
            }
            .task(id: notificationSummaryKey) { await readNotificationSetting() }
            .confirmationDialog("Log out of Orbitara on this iPhone?", isPresented: $confirmsLogOut, titleVisibility: .visible) {
                Button("Log out", role: .destructive) {
                    if case .failure(let message) = auth.signOut() { logoutError = message }
                }
            } message: {
                Text("Your chart and readings stay in your account. Log in again to see them.")
            }
            .alert("Couldn't log out", isPresented: Binding(
                get: { logoutError != nil }, set: { if !$0 { logoutError = nil } }
            )) {
                Button("OK", role: .cancel) { logoutError = nil }
            } message: {
                Text(logoutError ?? "Please try again.")
            }
            .alert("Store and purchases", isPresented: Binding(
                get: { membershipMessage != nil }, set: { if !$0 { membershipMessage = nil } }
            )) {
                Button("OK", role: .cancel) { membershipMessage = nil }
            } message: { Text(membershipMessage ?? "") }
            .sheet(isPresented: $showsDelete) { DeleteAccountSheet() }
            .sheet(isPresented: $showsPortraits) { PortraitPickerView() }
            .sheet(isPresented: $showsQuestions) { QuestionStoreView() }
            .sheet(isPresented: $showsPaywall) { PaywallView() }
            .sheet(item: $chartReader) { route in
                if let snapshot = chartModel.current(for: profile) {
                    ChartReaderSheet(root: route, snapshot: snapshot, profile: profile, onAsk: { question in
                        guard chartModel.current(for: profile) != nil else { return }
                        chartReader = nil
                        router.askDraft(question)
                    })
                }
            }
            .onChange(of: profile) { chartReader = nil }
            .onChange(of: ProfileStore.shared.lease) { chartReader = nil; path = []; dismissMembershipPresentation() }
            .onChange(of: router.tab) {
                if router.tab != .profile { chartReader = nil; dismissMembershipPresentation() }
            }
            .manageSubscriptionsSheet(isPresented: $managesSubscription)
            .fullScreenCover(isPresented: $showsLogin) {
                AuthView(isSignup: false, onBack: { showsLogin = false }, onSuccess: { showsLogin = false },
                         onNeedsProfile: {
                             showsLogin = false
                         })
            }
            .appliesNavigationInset()
        }
        .measuresNavigationInset()
        .fullPageNavigation(!path.isEmpty)
    }

    private enum MembershipAction { case manage, restore }

    private func performMembershipAction(_ action: MembershipAction) {
        guard membershipOperation == nil, router.tab == .profile, auth.isSignedIn else { return }
        let lease = ProfileStore.shared.lease
        let operation = UUID()
        membershipOperation = operation
        membershipMessage = nil
        Task {
            @MainActor func isCurrent() -> Bool {
                membershipOperation == operation && router.tab == .profile && ProfileStore.shared.isCurrent(lease)
            }
            defer { if membershipOperation == operation { membershipOperation = nil } }
            switch action {
            case .manage:
                let url = await PurchaseService.shared.managementURL(expected: lease)
                guard isCurrent() else { return }
                if let url, let host = url.host?.lowercased(), host != "apple.com", !host.hasSuffix(".apple.com") {
                    openURL(url) { accepted in
                        if !accepted, router.tab == .profile, ProfileStore.shared.isCurrent(lease) {
                            membershipMessage = "Couldn't open subscription settings. Please try again."
                        }
                    }
                } else {
                    managesSubscription = true
                }
            case .restore:
                let outcome = await PurchaseService.shared.restore(expected: lease)
                guard isCurrent() else { return }
                membershipMessage = outcome.message
            }
        }
    }

    private func dismissMembershipPresentation() {
        membershipOperation = nil
        membershipMessage = nil
        managesSubscription = false
    }

    @ViewBuilder private func destination(_ route: Route) -> some View {
        switch route {
        case .edit: EditProfileView(profile: profile)
        case .birthChart: BirthChartPage(profile: profile, onAsk: router.askDraft)
        case .invite: InviteView(profile: profile)
        case .studio: ChartStudioView(profile: profile, mode: .poster)
        case .savedReports: ReportLibraryView()
        case .natal: PersonalReportView(profile: profile, kind: .natal)
        case .year2027: PersonalReportView(profile: profile, kind: .year2027)
        case .compatibilityReports: CompatibilityEntry(profile: profile)
        case .person: CompatibilityView(profile: profile) { router.askDraft($0, topic: "Love") }
        case .usage: TelemetrySettingsView()
        case .streak: StreakView()
        case .live: SkyLiveManagementView()
        case .language: AskLanguageView()
        case .notifications: NotificationSettingsView(profile: profile)
        case .admin: AdminToolsView(profile: profile)
        case .questions: QuestionStoreView()
        }
    }

    // MARK: Header

    private func consumeInvite() {
        if router.inviteRequested { router.inviteRequested = false; path = [.invite] }
    }

    private var header: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 16))
        return layout {
            Button { showsPortraits = true } label: {
                Avatar(name: profile.name, size: 64, portraitID: profile.avatarId)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "pencil.circle.fill").font(.system(size: 22))
                            .foregroundStyle(Color.card, Color.ink)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Choose a portrait")
            .accessibilityHint("Change the picture on your profile")
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(profile.name.isEmpty ? "Add your name" : profile.name)
                        .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 28, lineHeight: 33, tracking: -0.3))
                        .foregroundStyle(profile.name.isEmpty ? Color.inkMuted : Color.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if account.isPremium { ProBadge(size: 20) }
                }
                Text((account.isPremium ? "Orbitara Pro" : "Free plan") + (StreakPresentation.current > 1 ? " · \(StreakPresentation.current)-day streak" : ""))
                    .textStyle(.todayBody.size(15, lineHeight: 20).weight(.medium))
                    .foregroundStyle(account.isPremium ? Color.gold : Color.inkSecondary)
            }.accessibilityElement(children: .combine)
        }
        .padding(.vertical, 6)
    }

    private var bigThree: [(String, String)] {
        if let chart {
            return [("Sun", chart.sun), chart.moon == "—" ? nil : ("Moon", chart.moon), chart.rising.map { ("Rising", $0) }].compactMap { $0 }
        }
        guard (1 ... 12).contains(profile.birthMonth), (1 ... 31).contains(profile.birthDay) else { return [] }
        return [("Sun", SunSign.name(profile: profile))]
    }

    /// A locked detail of the chart, or "Add" when it is missing.
    private func detail(_ title: String, _ symbol: String, _ value: String?) -> some View {
        LabeledContent {
            HStack(spacing: 6) {
                Text(value ?? "Add").lineLimit(1)
                if value != nil {
                    Image(systemName: "lock.fill").font(.system(size: 11)).foregroundStyle(.inkMuted)
                        .accessibilityLabel("Locked")
                }
            }
        } label: {
            Label(title, systemImage: symbol)
        }
    }

    private struct NotificationSummaryKey: Equatable {
        let session: ProfileSessionLease
        let showingProfile: Bool
    }

    private var notificationSummaryKey: NotificationSummaryKey {
        NotificationSummaryKey(session: ProfileStore.shared.lease,
            showingProfile: router.tab == .profile && path.isEmpty && scenePhase == .active)
    }

    private var birthDateText: String? {
        guard let year = Int(profile.birthYear), (1 ... 12).contains(profile.birthMonth), (1 ... 31).contains(profile.birthDay),
              let date = Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: profile.birthMonth, day: profile.birthDay))
        else { return nil }
        return date.formatted(.dateTime.day().month(.wide).year())
    }

    private var birthTimeText: String? {
        let parts = BirthClock.shared.normalize(raw: profile.birthTime)?.split(separator: ":") ?? []
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              let date = Calendar.current.date(from: DateComponents(hour: hour, minute: minute))
        else { return nil }
        return date.formatted(date: .omitted, time: .shortened)
    }

    private var missingDetails: [String] {
        [birthDateText == nil ? "date of birth" : nil, birthTimeText == nil ? "birth time" : nil, profile.birthPlace.isEmpty ? "birth place" : nil]
            .compactMap { $0 }
    }

    private func readNotificationSetting() async {
        let current = notificationSummaryKey
        guard current.showingProfile else { return }
        let authorization = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        guard !Task.isCancelled, current == notificationSummaryKey else { return }
        let allowed = authorization == .authorized || authorization == .provisional
        let fixed = DailyReminders.slots.filter(DailyReminders.isOn).count
        notificationSummary = DailyLoopRuntime.record?.settings.summary(authorized: allowed, fixedReminders: fixed) ?? ""
    }
}

/// Sun, Moon and Rising in three columns split by hairlines; tapping one fills a question about
/// it into Ask without sending it (Android: ProfileBigThree).
private struct ProfileBigThree: View {
    let placements: [(String, String)]
    let onAsk: (String) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 0))
        layout {
            ForEach(Array(placements.enumerated()), id: \.offset) { index, item in
                if index > 0 {
                    if dynamicTypeSize.isAccessibilitySize { Hairline() }
                    else { Rectangle().fill(Color.hairline).frame(width: 0.8).padding(.horizontal, 12) }
                }
                Button {
                    onAsk(Self.question(item.0, item.1))
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Eyebrow(item.0, color: .inkMuted)
                        Text(item.1)
                            .textStyle(.editorialTitle.size(22, lineHeight: 26))
                            .foregroundStyle(.ink)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                            .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.8)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(item.0) in \(item.1)")
                .accessibilityHint("Opens an Ask draft about your \(item.0) in \(item.1)")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    static func question(_ label: String, _ sign: String) -> String {
        switch label {
        case "Sun": "What does my Sun in \(sign) say about the life I'm meant to build?"
        case "Moon": "What does my Moon in \(sign) need from the people close to me?"
        default: "How do people see me with \(sign) rising, and how can I use that?"
        }
    }
}
