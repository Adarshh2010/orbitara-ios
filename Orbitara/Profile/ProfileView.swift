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
    @Environment(\.requestReview) private var requestReview
    @Environment(\.openURL) private var openURL
    @State private var chart: CastChart?
    @State private var showsLogin = false
    @State private var confirmsLogOut = false
    @State private var showsDelete = false
    @State private var notificationsOn: Bool?
    @State private var showsPaywall = false
    @State private var managesSubscription = false

    private var auth: AuthService { .shared }
    private var account: AccountState { .shared }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    header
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
                        if chart.timeUnknown {
                            Text("Cast for 12:00. Add your birth time and your ascendant and houses appear; your planets read the same either way.")
                                .textStyle(.todayCaption)
                                .foregroundStyle(.inkSecondary)
                        }
                    } header: {
                        Text("Your birth chart")
                    }
                    .listRowBackground(Color.card)
                }

                Section("Account") {
                    Button {
                        if account.isPremium { managesSubscription = true } else { showsPaywall = true }
                    } label: {
                        LabeledContent {
                            Text(account.isPremium ? "Manage" : "")
                        } label: {
                            Label(account.isPremium ? "Orbitara Pro" : "Get Orbitara Pro", systemImage: "sparkles")
                                .foregroundStyle(account.isPremium ? Color.ink : Color.gold)
                        }
                    }
                    if auth.isSignedIn {
                        LabeledContent {
                            Text(account.questionsAvailable.map { $0 == 1 ? "1 left" : "\($0) left" } ?? "—")
                        } label: {
                            Label("Questions", systemImage: "bubble.left")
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

                Section("Library") {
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
                        requestReview()
                    } label: {
                        Label("Rate Orbitara", systemImage: "star")
                    }
                    Link(destination: URL(string: "https://myorbitara.app/terms.html")!) {
                        Label("Terms of use", systemImage: "doc.text")
                    }
                    Link(destination: URL(string: "https://myorbitara.app/privacy.html")!) {
                        Label("Privacy policy", systemImage: "hand.raised")
                    }
                }
                .listRowBackground(Color.card)

                if auth.isSignedIn {
                    Section {
                        Button("Log out") { confirmsLogOut = true }
                            .foregroundStyle(.ink)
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
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    CelestialThemeSwitch(width: 48, height: 26)
                }
            }
            .task(id: profile) { chart = CastChart(profile) }
            .task(id: auth.accountKey) {
                AccountState.shared.reset(for: auth.accountKey)
                await AccountState.shared.refresh()
            }
            .task { await readNotificationSetting() }
            .confirmationDialog("Log out of Orbitara on this iPhone?", isPresented: $confirmsLogOut, titleVisibility: .visible) {
                Button("Log out", role: .destructive) { auth.signOut() }
            } message: {
                Text("Your chart and readings stay in your account. Log in again to see them.")
            }
            .sheet(isPresented: $showsDelete) { DeleteAccountSheet() }
            .sheet(isPresented: $showsPaywall) { PaywallView() }
            .manageSubscriptionsSheet(isPresented: $managesSubscription)
            .fullScreenCover(isPresented: $showsLogin) {
                AuthView(isSignup: false, onBack: { showsLogin = false }, onSuccess: { showsLogin = false },
                         onNeedsProfile: {
                             showsLogin = false
                             ProfileStore.shared.clear()
                             OnboardingDraft.clear()
                         })
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 16) {
            Avatar(name: profile.name, size: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.name.isEmpty ? "Add your name" : profile.name)
                    .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 28, lineHeight: 33, tracking: -0.3))
                    .foregroundStyle(profile.name.isEmpty ? Color.inkMuted : Color.ink)
                    .lineLimit(1)
                Text(account.isPremium ? "Orbitara Pro" : "Free plan")
                    .textStyle(.todayBody.size(15, lineHeight: 20).weight(.medium))
                    .foregroundStyle(account.isPremium ? Color.gold : Color.inkSecondary)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private var bigThree: [(String, String)] {
        if let chart {
            return [("Sun", chart.sun), ("Moon", chart.moon), chart.rising.map { ("Rising", $0) }].compactMap { $0 }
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
        let parts = profile.birthTime.split(separator: ":")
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

/// The reader's chart, cast on the phone by the shared core. Noon when the time is unknown; no
/// ascendant without a birth place.
struct CastChart: Equatable {
    let bodies: [WheelBody]
    let ascendant: Double?
    let sun: String
    let moon: String
    let rising: String?
    let timeUnknown: Bool

    init?(_ profile: UserProfile) {
        guard let year = Int32(profile.birthYear), (1 ... 12).contains(profile.birthMonth), (1 ... 31).contains(profile.birthDay) else { return nil }
        let parts = profile.birthTime.split(separator: ":").compactMap { Int($0) }
        let timeKnown = parts.count == 2 && (0 ... 23).contains(parts[0]) && (0 ... 59).contains(parts[1])
        let placeKnown = profile.latitude != nil && profile.longitude != nil
        guard let chart = Sky.shared.castNatal(
            year: year, month: Int32(profile.birthMonth), day: Int32(profile.birthDay),
            time24: timeKnown ? profile.birthTime : "12:00",
            zoneId: profile.timeZoneId ?? TimeZone.current.identifier,
            latitude: profile.latitude ?? 0, longitude: profile.longitude ?? 0
        ), !chart.planets.isEmpty else { return nil }
        let western = Sky.shared.westernView(chart: chart, year: year, month: Int32(profile.birthMonth), day: Int32(profile.birthDay))
        let planets = western.planets
        func planet(_ name: String) -> PlanetPosition? { planets.first { $0.name.caseInsensitiveCompare(name) == .orderedSame } }
        bodies = planets
            .filter { $0.name != "Ascendant" }
            .map { WheelBody(name: $0.name, longitude: $0.longitude, isRetrograde: $0.isRetrograde, house: Int($0.house)) }
        let showsAngles = placeKnown && timeKnown
        ascendant = showsAngles ? planet("Ascendant")?.longitude : nil
        sun = planet("Sun")?.rasiName ?? SunSign.name(month: profile.birthMonth, day: profile.birthDay)
        moon = planet("Moon")?.rasiName ?? "—"
        rising = showsAngles && !western.ascendant.isEmpty ? western.ascendant : nil
        timeUnknown = !timeKnown
    }
}

/// Sun, Moon and Rising in three columns split by hairlines; tapping one fills a question about
/// it into Ask without sending it (Android: ProfileBigThree).
private struct ProfileBigThree: View {
    let placements: [(String, String)]
    let onAsk: (String) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(placements.enumerated()), id: \.offset) { index, item in
                if index > 0 {
                    Rectangle().fill(Color.hairline).frame(width: 0.8).padding(.horizontal, 12)
                }
                Button {
                    onAsk(Self.question(item.0, item.1))
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Eyebrow(item.0, color: .inkMuted)
                        Text(item.1)
                            .textStyle(.ritual.size(22, lineHeight: 26))
                            .foregroundStyle(.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(item.0) in \(item.1)")
                .accessibilityHint("Asks about your \(item.0) in \(item.1)")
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
