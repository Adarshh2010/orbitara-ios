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
    @State private var chartModel = ChartPageModel.live()
    private var chart: CastChart? { chartModel.current(for: profile).map(CastChart.init) }
    @State private var showsLogin = false
    @State private var confirmsLogOut = false
    @State private var logoutError: String?
    @State private var showsDelete = false
    @State private var notificationsOn: Bool?
    @State private var showsPaywall = false
    @State private var showsQuestions = false
    @State private var managesSubscription = false
    @State private var showsInvite = false
    @State private var showsPortraits = false
    #if DEBUG
    /// Captures only (`-orbitaraProfilePage edit`, `streak`, `notifications`…): open that page.
    @State private var debugPage: String?
    #endif

    private var auth: AuthService { .shared }
    private var account: AccountPresentation { .shared }

    var body: some View {
        NavigationStack {
            List {
                Text("Profile")
                    .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 38, lineHeight: 44, tracking: -0.3))
                    .foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 4, bottom: 0, trailing: 4))
                Section {
                    header
                    NavigationLink("Edit profile") { EditProfileView(profile: profile) }
                    if !bigThree.isEmpty {
                        ProfileBigThree(placements: bigThree) { router.ask($0) }
                            .padding(.vertical, 4)
                    }
                }
                .listRowBackground(Color.card)

                if let chart {
                    Section {
                        NavigationLink {
                            BirthChartPage(profile: profile) { router.send($0, topic: nil) }
                        } label: {
                            NatalWheel(bodies: chart.bodies, ascendant: chart.ascendant)
                                .aspectRatio(1, contentMode: .fit)
                                .padding(.vertical, 8)
                                .accessibilityLabel("Your birth chart. Opens the full chart.")
                        }
                        if let note = chart.birthNote {
                            Text(note)
                                .textStyle(.todayCaption)
                                .foregroundStyle(.inkSecondary)
                        }
                    } header: {
                        Text("Your birth chart")
                    }
                    .listRowBackground(Color.card)
                }

                Section {
                    ProfileMembershipCard(isPro: account.isPremium) {
                        if account.isPremium { managesSubscription = true } else { showsPaywall = true }
                    }
                }.listRowBackground(Color.card)

                Section("Account") {
                    if auth.isSignedIn {
                        LabeledContent {
                            Text(account.questionsAvailable.map { $0 == 1 ? "1 left" : "\($0) left" } ?? "—")
                        } label: {
                            Label("Questions", systemImage: "bubble.left")
                        }
                        if !account.isPremium {
                            Button { showsQuestions = true } label: { Label("Buy more questions", systemImage: "plus.bubble") }
                        }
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
                    NavigationLink { InviteView(profile: profile) } label: { Label("Invite a friend", systemImage: "person.badge.plus") }
                }.listRowBackground(Color.card)

                Section("Library") {
                    NavigationLink { ChartStudioView(profile: profile, mode: .poster) } label: {
                        Label("Chart print studio", systemImage: "printer")
                    }
                    NavigationLink { PersonalReportView(profile: profile, kind: .natal) } label: {
                        Label("Your Birth Chart reading", systemImage: "sun.max")
                    }
                    NavigationLink { PersonalReportView(profile: profile, kind: .year2027) } label: {
                        Label("Your 2027", systemImage: "calendar")
                    }
                    NavigationLink {
                        CompatibilityReportEntry(profile: profile)
                    } label: {
                        Label("Compatibility reports", systemImage: "doc.text")
                    }
                    NavigationLink {
                        CompatibilityView(profile: profile) { router.send($0, topic: "Love") }
                    } label: {
                        LabeledContent {
                            Text(YourPersonStore.shared.current?.firstName ?? "Add")
                        } label: {
                            Label("Your person", systemImage: "person.2")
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
                    NavigationLink { TelemetrySettingsView() } label: { Label("Usage and diagnostics", systemImage: "chart.bar") }
                }.listRowBackground(Color.card)

                Section("Days in tune") {
                    NavigationLink {
                        StreakView()
                    } label: {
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
                    NavigationLink { SkyLiveManagementView() } label: { Label("Live Activities", systemImage: "livephoto") }
                    NavigationLink {
                        AskLanguageView()
                    } label: {
                        Label("Ask language", systemImage: "character.bubble")
                    }
                    NavigationLink {
                        NotificationSettingsView(profile: profile)
                    } label: {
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
                        NavigationLink { AdminToolsView(profile: profile) } label: {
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

                Section {
                    PageEnd(line: "Orbitara \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
                        .padding(.vertical, 12)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                        Button("Delete account", role: .destructive) { showsDelete = true }
                    }
                    .listRowBackground(Color.card)
                }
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
            #if DEBUG
            .navigationDestination(item: $debugPage) { page in
                switch page {
                case "edit": EditProfileView(profile: profile)
                case "streak": StreakView()
                case "language": AskLanguageView()
                case "notifications": NotificationSettingsView(profile: profile)
                case "usage": TelemetrySettingsView()
                case "live": SkyLiveManagementView()
                case "invite": InviteView(profile: profile)
                case "studio": ChartStudioView(profile: profile, mode: .poster)
                case "questions": QuestionStoreView()
                default: EmptyView()
                }
            }
            .task {
                guard let page = UserDefaults.standard.string(forKey: "orbitaraProfilePage") else { return }
                try? await Task.sleep(for: .seconds(1))
                debugPage = page
            }
            #endif
            .navigationDestination(isPresented: $showsInvite) { InviteView(profile: profile) }
            .task { consumeInvite() }
            .onChange(of: router.inviteRequested) { consumeInvite() }
            .task(id: ChartProfileKey(profile: profile)) { await chartModel.load(profile) }
            .task(id: auth.accountKey) {
                AccountPresentation.shared.reset(for: auth.accountKey)
                await AccountPresentation.shared.refresh()
            }
            .task { await readNotificationSetting() }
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
            .sheet(isPresented: $showsDelete) { DeleteAccountSheet() }
            .sheet(isPresented: $showsPortraits) { PortraitPickerView() }
            .sheet(isPresented: $showsQuestions) { QuestionStoreView() }
            .sheet(isPresented: $showsPaywall) { PaywallView() }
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
    }

    // MARK: Header

    private func consumeInvite() {
        if router.inviteRequested { router.inviteRequested = false; showsInvite = true }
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
                Text(profile.name.isEmpty ? "Add your name" : profile.name)
                    .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 28, lineHeight: 33, tracking: -0.3))
                    .foregroundStyle(profile.name.isEmpty ? Color.inkMuted : Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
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
        return [("Sun", SunSign.name(month: profile.birthMonth, day: profile.birthDay))]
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

    private var notificationSummary: String {
        guard let on = notificationsOn else { return "" }
        guard on else { return "Off" }
        let count = DailyReminders.slots.filter(DailyReminders.isOn).count
        return count == 0 ? "Off" : count == DailyReminders.slots.count ? "On" : "\(count) on"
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
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationsOn = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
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
