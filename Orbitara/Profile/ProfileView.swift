import OrbitaraCore
import StoreKit
import SwiftUI
import UIKit
import UserNotifications

/// Profile (Android: ui/profile/ProfileScreen.kt): who the reader is, their Big Three and wheel,
/// then the grouped rows: account, library, chart, preferences, support, log out and delete.
/// Rows Android has for features not on iPhone yet (Pro, invites, compatibility, 2027, your
/// person, streaks, Ask language) come back as those features are ported (see PORTING.md).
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

    private var auth: AuthService { .shared }
    private var account: AccountState { .shared }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    if !bigThree.isEmpty {
                        ProfileBigThree(placements: bigThree) { router.ask($0) }
                            .padding(.top, 22)
                    }
                    if let chart {
                        Eyebrow("Your birth chart", color: .inkMuted)
                            .padding(.top, 32)
                        chartCard(chart)
                            .padding(.top, 12)
                    }
                    groups
                        .padding(.top, 32)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .background {
                ZStack {
                    Color.canvas
                    EngravedSky(plate: SkyRotation.forSlot("profile"), placement: .headerEnd, intensity: 0.2)
                }
                .ignoresSafeArea()
            }
            .toolbar(.hidden, for: .navigationBar)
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
                    .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 32, lineHeight: 38, tracking: -0.3))
                    .foregroundStyle(profile.name.isEmpty ? Color.inkMuted : Color.ink)
                    .lineLimit(1)
                Text(account.isPremium ? "Orbitara Pro" : "Free plan")
                    .textStyle(.todayBody.size(15, lineHeight: 20).weight(.medium))
                    .foregroundStyle(account.isPremium ? Color.gold : Color.inkSecondary)
            }
            Spacer(minLength: 0)
            CelestialThemeSwitch(width: 48, height: 26)
        }
        .padding(.top, 16)
    }

    private var bigThree: [(String, String)] {
        if let chart {
            return [("Sun", chart.sun), ("Moon", chart.moon), chart.rising.map { ("Rising", $0) }].compactMap { $0 }
        }
        guard (1 ... 12).contains(profile.birthMonth), (1 ... 31).contains(profile.birthDay) else { return [] }
        return [("Sun", SunSign.name(month: profile.birthMonth, day: profile.birthDay))]
    }

    private func chartCard(_ chart: CastChart) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(alignment: .leading, spacing: 12) {
            NatalWheel(bodies: chart.bodies, ascendant: chart.ascendant)
                .aspectRatio(1, contentMode: .fit)
                .padding(12)
            if chart.timeUnknown {
                Text("Cast for 12:00. Add your birth time and your ascendant and houses appear; your planets read the same either way.")
                    .textStyle(.todayCaption)
                    .foregroundStyle(.inkSecondary)
                    .padding([.horizontal, .bottom], 16)
            }
        }
        .background(Color.card, in: shape)
        .overlay(shape.strokeBorder(Color.hairline, lineWidth: 0.6))
    }

    // MARK: Groups

    private var groups: some View {
        VStack(alignment: .leading, spacing: 28) {
            ProfileGroup(title: "Account") {
                if auth.isSignedIn {
                    let left = account.questionsAvailable
                    ProfileRow(title: "Questions", symbol: "bubble.left",
                               value: left.map { $0 == 1 ? "1 left" : "\($0) left" }, chevron: false, last: auth.email == nil)
                    if let email = auth.email, !email.isEmpty {
                        ProfileRow(title: "Signed in as", symbol: "envelope", value: email, chevron: false, last: true)
                    }
                } else {
                    ProfileRow(title: "Log in", symbol: "person.crop.circle", accent: true, last: true) { showsLogin = true }
                }
            }

            ProfileGroup(title: "Library") {
                let written = JournalStore.shared.entries.count
                ProfileRow(title: "Journal", symbol: "book", value: written == 0 ? nil : String(written), last: true) { router.tab = .journal }
            }

            ProfileGroup(title: "Your chart", footer: missingDetails.isEmpty ? "Birth details are locked to keep your chart exact." : nil) {
                ProfileRow(title: "Date of birth", symbol: "calendar", value: birthDateText ?? "Add", chevron: false, locked: birthDateText != nil)
                ProfileRow(title: "Birth time", symbol: "clock", value: birthTimeText ?? "Add", chevron: false, locked: birthTimeText != nil)
                ProfileRow(title: "Birth place", symbol: "mappin.and.ellipse",
                           value: profile.birthPlace.isEmpty ? "Add" : profile.birthPlace,
                           chevron: false, locked: !profile.birthPlace.isEmpty, last: true)
            }

            ProfileGroup(title: "Preferences") {
                ProfileRow(title: "Daily notifications", symbol: "bell",
                           value: notificationsOn.map { $0 ? "On" : "Off" }) {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
                ProfileToggleRow(title: "Dark mode", symbol: "moon", isOn: Binding(
                    get: { appearance.isDark },
                    set: { appearance.set(dark: $0) }
                ))
            }

            ProfileGroup(title: "Support") {
                ProfileRow(title: "Help", symbol: "envelope") {
                    if let url = URL(string: "mailto:support@myorbitara.app") { openURL(url) }
                }
                ProfileRow(title: "Rate Orbitara", symbol: "star") { requestReview() }
                ProfileRow(title: "Terms of use", symbol: "doc.text") {
                    if let url = URL(string: "https://myorbitara.app/terms.html") { openURL(url) }
                }
                ProfileRow(title: "Privacy policy", symbol: "lock.shield", last: true) {
                    if let url = URL(string: "https://myorbitara.app/privacy.html") { openURL(url) }
                }
            }

            if auth.isSignedIn {
                ProfileGroup(title: nil) {
                    ProfileRow(title: "Log out", chevron: false) { confirmsLogOut = true }
                    ProfileRow(title: "Delete account", chevron: false, destructive: true, last: true) { showsDelete = true }
                }
            }
        }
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

/// A titled group of rows on one card (Android: ProfileGroup).
struct ProfileGroup<Content: View>: View {
    let title: String?
    var footer: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Eyebrow(title, color: .inkMuted)
                    .padding(.leading, 4)
            }
            let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
            VStack(spacing: 0) { content }
                .background(Color.card, in: shape)
                .overlay(shape.strokeBorder(Color.hairline, lineWidth: 0.6))
            if let footer {
                Text(footer)
                    .textStyle(.todayCaption)
                    .foregroundStyle(.inkMuted)
                    .padding(.horizontal, 4)
            }
        }
    }
}

/// One row (Android: ProfileRow): an icon, the title, an optional value, and a chevron or lock.
struct ProfileRow: View {
    let title: String
    var symbol: String?
    var value: String?
    var chevron = true
    var locked = false
    var accent = false
    var destructive = false
    var last = false
    var action: (() -> Void)?

    var body: some View {
        let row = HStack(spacing: 14) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 16))
                    .foregroundStyle(accent ? Color.gold : Color.inkSecondary)
                    .frame(width: 22)
            }
            Text(title)
                .textStyle(.bodyLarge)
                .foregroundStyle(destructive ? Color.red : accent ? Color.gold : Color.ink)
            Spacer(minLength: 12)
            if let value {
                Text(value)
                    .textStyle(.bodyMedium)
                    .foregroundStyle(.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            if locked {
                Image(systemName: "lock.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.inkMuted)
            } else if chevron, action != nil {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.inkMuted)
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .contentShape(Rectangle())

        VStack(spacing: 0) {
            if let action {
                Button(action: action) { row }
                    .buttonStyle(.plain)
            } else {
                row
                    .accessibilityElement(children: .combine)
            }
            if !last {
                Hairline().padding(.leading, symbol == nil ? 16 : 52)
            }
        }
    }
}

/// A row with a switch (Android: ProfileRow with `toggle`).
struct ProfileToggleRow: View {
    let title: String
    let symbol: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 16))
                    .foregroundStyle(.inkSecondary)
                    .frame(width: 22)
                Text(title)
                    .textStyle(.bodyLarge)
                    .foregroundStyle(.ink)
            }
        }
        .tint(.gold)
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .sensoryFeedback(.selection, trigger: isOn)
    }
}
