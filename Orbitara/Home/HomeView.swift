import OrbitaraCore
import SwiftUI

/// Today, the screen people open every day (Android: ui/home/TodayHomeScreen.kt).
///
/// In the order a person wants them: today's reading for their sign, tonight's Moon, then (still
/// to port) one question worth asking. One continuous page of open type over the sign's engraved
/// sky, sections separated by a hairline and space.
struct HomeView: View {
    let profile: UserProfile

    @Environment(AppRouter.self) private var router
    @State private var reading: DailyReading?
    @State private var moon: LocalMoonSky?
    @State private var dateKey = DailyHoroscopeService.dateKey()

    private var sign: String { SunSign.name(month: profile.birthMonth, day: profile.birthDay) }

    /// The reader's own sign on this account's first open here, then a different engraving each
    /// launch, as Android's SkyRotation decides it.
    private var topPlate: SkyPlate { SkyRotation.today(sign: SkyPlate.forSign(sign)) }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.canvas.ignoresSafeArea()
                EngravedSky(plate: topPlate, placement: .headerEnd, intensity: 0.85)
                LowerSky(plate: SkyRotation.forSlot("today_foot", pool: SkyRotation.companions))

                ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                            .padding(.top, 20)

                        VStack(alignment: .leading, spacing: 0) {
                            HoroscopeCardView(signName: sign, reading: reading)
                            SectionBreak()
                            moonSection
                                .id("moon")
                            SectionBreak()
                            QuestionCardView(profile: profile)
                                .id("questions")
                        }
                        .padding(.horizontal, 24)
                        .padding(.top, 28)

                        // Clearance for the floating tab bar.
                        Spacer(minLength: 140)
                    }
                }
                .scrollIndicators(.hidden)
                .refreshable { await load(force: true) }
                .task {
                    if let section = DebugLaunch.scrollTo {
                        try? await Task.sleep(for: .seconds(2))
                        proxy.scrollTo(section, anchor: .top)
                    }
                }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .task(id: dateKey) { await load(force: false) }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            dateKey = DailyHoroscopeService.dateKey()
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                CelestialThemeSwitch(width: 56, height: 30)
                Spacer()
                Avatar(name: profile.name)
            }
            .padding(.horizontal, 20)

            VStack(alignment: .leading, spacing: 8) {
                Eyebrow(Self.dateLine(), color: .inkMuted)
                Text(greeting)
                    .textStyle(.heroHeadline.size(27, lineHeight: 32))
                    .foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, 24)
            .padding(.top, 22)
        }
    }

    private var greeting: String {
        let salutation = switch Calendar.current.component(.hour, from: .now) {
        case 5 ... 11: "Good morning"
        case 12 ... 16: "Good afternoon"
        case 17 ... 21: "Good evening"
        default: "Still up"
        }
        let first = profile.name.split(separator: " ").first.map(String.init)
        return first.map { "\(salutation), \($0)" } ?? salutation
    }

    private static func dateLine() -> String {
        let f = DateFormatter()
        f.dateFormat = "EEEE, d MMMM"
        return f.string(from: .now)
    }

    // MARK: Moon

    private var moonSection: some View {
        MoonCardView(sky: moon, hasLocalHorizon: hasHorizon, onAsk: router.ask)
    }

    /// Android falls back to the birth place when the phone's own location is not available, so
    /// rise and set are for a real place either way.
    private var hasHorizon: Bool { profile.latitude != nil && profile.longitude != nil }

    // MARK: Loading

    /// Starts from the phone's cache, so a returning reader sees today's reading on the first
    /// frame; then the shared reading from the backend; then tomorrow's, so the card turns over at
    /// local midnight with nothing to wait for.
    private func load(force: Bool) async {
        let today = dateKey
        if !force, let cached = DailyHoroscopeService.cached(sign: sign, date: today) {
            reading = cached
        }
        if reading == nil || force {
            if let fresh = await DailyHoroscopeService.fetch(sign: sign, date: today) {
                reading = fresh
            }
        }
        WidgetBridge.save(profile: profile, sign: sign, reading: reading, dateKey: today)
        await DailyReminders.reschedule(profile: profile)
        // Phase and illumination are the same everywhere on Earth; rise and set need a real
        // horizon and are not shown without one.
        moon = Sky.shared.moon(
            latitude: profile.latitude ?? 0,
            longitude: profile.longitude ?? 0,
            zoneId: TimeZone.current.identifier,
            epochMs: Int64(Date().timeIntervalSince1970 * 1000),
            placeLabel: ""
        )
        if let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: .now) {
            let key = DailyHoroscopeService.dateKey(tomorrow)
            if DailyHoroscopeService.cached(sign: sign, date: key) == nil {
                _ = await DailyHoroscopeService.fetch(sign: sign, date: key)
                await DailyReminders.reschedule(profile: profile)
            }
        }
    }
}

/// Space, a hairline, space: the only thing between sections on Today.
struct SectionBreak: View {
    var body: some View {
        Hairline()
            .padding(.top, 40)
            .padding(.bottom, 32)
    }
}

/// The reader's initials in a circle with a hairline edge (Android: UserAvatarView).
struct Avatar: View {
    let name: String
    var size: CGFloat = 40

    var body: some View {
        Text(initials(for: name))
            .textStyle(.todayBody.size(15).weight(.semibold))
            .foregroundStyle(.ink)
            .frame(width: size, height: size)
            .background(Color.card, in: Circle())
            .overlay(Circle().strokeBorder(Color.hairline, lineWidth: 1))
            .accessibilityLabel("Profile")
    }
}
