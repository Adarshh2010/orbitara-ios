import OrbitaraCore
import SwiftUI

/// Today, the screen people open every day (Android: ui/home/TodayHomeScreen.kt).
///
/// Today's reading for their sign, tonight's Moon, then one question worth asking.
/// One continuous page of open type over the sign's engraved
/// sky, sections separated by a hairline and space.
struct HomeView: View {
    let profile: UserProfile

    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var reading: DailyReading?
    @State private var readingOwner = ""
    @State private var readingDate = ""
    @State private var readingSign = ""
    @State private var moon: LocalMoonSky?
    @State private var selection = DailyReadingSelectionStore.shared
    @State private var chartModel = ChartPageModel.live()
    @State private var loadFinished = false
    @State private var showsMoonHistory = false
    @State private var dateKey = DailyHoroscopeService.dateKey()
    @State private var compactProgress: CGFloat = 0
    @State private var skyTension: String?

    private var sunSign: String { SunSign.name(month: profile.birthMonth, day: profile.birthDay) }
    private var chartReady: Bool { chartModel.current(for: profile) != nil || chartModel.hasFailed(for: profile) }
    private var choice: DailyReadingChoice? { DailyReadingChoiceBridge.resolve(saved: selection.saved, sun: sunSign, chart: chartModel.current(for: profile)) }
    private var readingReady: Bool { choice?.requested == "SUN" || chartReady }
    private var sign: String { choice?.sign ?? sunSign }
    private var readingKey: String { "\(AuthService.shared.accountKey):\(dateKey):\(choice?.requested ?? "SUN"):\(readingReady ? sign : "waiting-chart")" }
    private var firstName: String { profile.name.split(separator: " ").first.map(String.init) ?? "" }
    private struct LoadKey: Equatable { let profile: UserProfile; let reading: String }
    private var displayedReading: DailyReading? {
        profile == ProfileStore.shared.profile && readingOwner == AuthService.shared.accountKey && readingDate == dateKey && readingSign == sign && readingReady ? reading : nil
    }

    /// The reader's own sign on this account's first open here, then a different engraving each
    /// launch, as Android's SkyRotation decides it.
    private var topPlate: SkyPlate { SkyRotation.today(sign: SkyPlate.forSign(sign)) }

    var body: some View {
        let reading = displayedReading
        NavigationStack {
            ZStack {
                Color.canvas.ignoresSafeArea()
                ElementWash(plate: topPlate)
                EngravedSky(plate: topPlate, placement: .headerEnd, intensity: 0.85)
                LowerSky(plate: SkyRotation.forSlot("today_foot", pool: SkyRotation.companions))

                ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                            .padding(.top, 20)

                        VStack(alignment: .leading, spacing: 0) {
                            if let announcement = RemoteConfigStore.shared.announcement {
                                AnnouncementCard(announcement: announcement).padding(.bottom, 28)
                            }
                            if let choice {
                                ReadingSignPicker(choice: choice, loading: !readingReady, onSelect: selection.select)
                                    .padding(.bottom, 24)
                            }
                            if loadFinished && reading == nil && readingReady {
                                Text("Your reading is taking a little longer.").textStyle(.todayBody)
                                Button("Try again") { Task { await load(force: true) } }.frame(minHeight: 44)
                            } else {
                                HoroscopeCardView(signName: sign, reading: reading, day: readingDate, profile: profile).id(readingKey)
                            }
                            if let reading {
                                ShareCardButton(input: ShareCardInput(kind: .day, sign: sign, title: TodayText.headline(reading), date: Date.now.formatted(.dateTime.day().month(.wide)),
                                    provenance: reading.why.isEmpty ? [] : [reading.why], embrace: reading.embrace, release: reading.release,
                                    colour: reading.luckyColor, focus: reading.focus, dayKey: dateKey), title: "My day, in one card").tint(.gold).padding(.top, 12)
                                ShareCardButton(input: ShareCardInput(kind: .reading, name: profile.name, sign: sign, title: "\(sign) today", body: reading.text,
                                    provenance: reading.why.isEmpty ? [] : [reading.why]), title: "Make a reading card").tint(.gold)
                                ReadingTextShareButton(text: "Today · \(sign)\n\n\(reading.headline)\n\n\(reading.text)\n\nOrbitara", title: "Share today’s reading")
                                .tint(.gold).padding(.top, 12)
                            }
                            if let skyTension {
                                SectionBreak()
                                Text("A tense sky today").textStyle(.editorialTitle.size(22, lineHeight: 28)).foregroundStyle(.ink)
                                Text(skyTension).textStyle(.todayCaption).foregroundStyle(.inkSecondary).padding(.top, 4)
                                if RemoteConfigStore.shared.isEnabled("orba") {
                                    Button("Take three quiet minutes in Orba") {
                                        router.wellnessPage = "orba"; router.tab = .explore
                                    }.textStyle(.todayCaption.size(14)).tint(.gold).frame(minHeight: 44)
                                }
                            }
                            SectionBreak()
                            NavigationLink {
                                CompatibilityView(profile: profile) { router.send($0, topic: "Love") }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Eyebrow("Your person")
                                        Text(YourPersonStore.shared.current?.firstName ?? "Someone on your mind?").textStyle(.heroHeadline.size(28, lineHeight: 34))
                                        Text("Read your connection").textStyle(.todayBody)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                }
                                .foregroundStyle(.ink).padding(.vertical, 12)
                            }
                            SectionBreak()
                            NavigationLink("Put today's reading on your home screen") { WidgetGuideView() }
                                .textStyle(.todayBody).tint(.gold).frame(minHeight: 44)
                            ReadingTimelineView(sign: sign, today: dateKey).padding(.top, 32)
                            SectionBreak()
                            moonSection.id("moon")
                            SectionBreak()
                            QuestionCardView(profile: profile).id("questions")
                        }
                        .padding(.horizontal, 24)
                        .padding(.top, 28)

                        // The page closes like a printed one instead of running out into blank canvas.
                        PageEnd(title: firstName.isEmpty ? "That's your day." : "That's your day, \(firstName).",
                                line: "A new reading tomorrow")
                            .padding(.top, 64)
                        // Clearance for the tab bar.
                        Spacer(minLength: 72)
                    }
                    .background {
                        GeometryReader { geometry in
                            Color.clear.preference(key: TodayScrollOffset.self,
                                value: geometry.frame(in: .named("todayScroll")).minY)
                        }
                    }
                }
                .coordinateSpace(name: "todayScroll")
                .onPreferenceChange(TodayScrollOffset.self) { offset in
                    compactProgress = min(1, max(0, (-offset - 56) / 36))
                }
                .scrollIndicators(.hidden)
                .refreshable { await RemoteConfigStore.shared.refresh(force: true); await load(force: true) }
                .task {
                    if let section = router.homeSection ?? DebugLaunch.scrollTo {
                        try? await Task.sleep(for: .seconds(2))
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 1.6)) { proxy.scrollTo(section, anchor: .top) }
                        router.homeSection = nil
                    }
                }
                .onChange(of: router.homeSection) { _, section in
                    guard let section else { return }
                    withAnimation(reduceMotion ? nil : .default) { proxy.scrollTo(section, anchor: .top) }
                    router.homeSection = nil
                }
                }
            }
            .overlay(alignment: .top) { compactBar }
            .background { HomeOfferHost(profile: profile, sign: sign) }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showsMoonHistory) { MoonHistoryView(profile: profile, onAsk: router.ask) }
            .appliesNavigationInset()
        }
        .measuresNavigationInset()
        .task(id: ChartProfileKey(profile: profile)) {
            await chartModel.load(profile)
            if DebugLaunch.page == "moonHistory" { showsMoonHistory = true }
        }
        .task(id: LoadKey(profile: profile, reading: readingKey)) {
            skyTension = SkyTension.shared.today(jd: PlanetaryTransitEngine.shared.julianDay(epochMs: Int64(Date().timeIntervalSince1970 * 1000)))
            StreakStore.shared.checkIn()
            await load(force: false)
        }
        .onChange(of: router.tab) { _, tab in
            if tab != .home { showsMoonHistory = false }
            else { recordShownReading() }
        }
        .onChange(of: reading) { recordShownReading() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                dateKey = DailyHoroscopeService.dateKey()
                if ReadingRecordStore.shared.loadFailed { ReadingRecordStore.shared.reload() }
                recordShownReading()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            dateKey = DailyHoroscopeService.dateKey()
        }
    }

    // MARK: Header

    private var compactBar: some View {
        Text("Today")
            .textStyle(.todayBody.weight(.semibold))
            .foregroundStyle(.ink)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Color.canvas.opacity(0.94).ignoresSafeArea(edges: .top))
            .overlay(alignment: .bottom) { Hairline() }
            .opacity(compactProgress)
            .allowsHitTesting(false)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHidden(compactProgress < 0.95)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                CelestialThemeSwitch(width: 56, height: 30)
                Spacer()
                NavigationLink {
                    StreakView()
                } label: {
                    StreakMark(days: StreakPresentation.current).frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                Button { router.tab = .profile } label: { Avatar(name: profile.name, portraitID: profile.avatarId).frame(width: 44, height: 44) }
                    .buttonStyle(.plain)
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
        MoonCardView(sky: moon, hasLocalHorizon: hasHorizon, onAsk: router.ask, onHistory: { showsMoonHistory = true })
    }

    /// Android falls back to the birth place when the phone's own location is not available, so
    /// rise and set are for a real place either way.
    private var hasHorizon: Bool { profile.latitude != nil && profile.longitude != nil }

    // MARK: Loading

    private func recordShownReading() {
        guard router.tab == .home, scenePhase == .active, profile == ProfileStore.shared.profile, readingOwner == AuthService.shared.accountKey,
              readingDate == dateKey, readingSign == sign, readingReady,
              let reading, !reading.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        Telemetry.shared.record(.feature(.dailyCard), owner: readingOwner)
        ReadingRecordStore.shared.record(KeptReading(dateKey: dateKey, headline: TodayText.headline(reading),
            text: TodayText.paragraphs(reading.text).joined(separator: "\n\n")), expectedAccount: readingOwner)
    }

    /// Starts from the phone's cache, so a returning reader sees today's reading on the first
    /// frame; then the shared reading from the backend; then tomorrow's, so the card turns over at
    /// local midnight with nothing to wait for.
    private func load(force: Bool) async {
        guard readingReady, profile == ProfileStore.shared.profile else { reading = nil; loadFinished = false; return }
        let today = dateKey
        let requestedSign = sign
        let key = readingKey
        loadFinished = false
        readingOwner = AuthService.shared.accountKey
        readingDate = today
        readingSign = requestedSign
        reading = DailyHoroscopeService.cached(sign: requestedSign, date: today)
        if !force, let cached = DailyHoroscopeService.cached(sign: requestedSign, date: today) {
            reading = cached
        }
        if reading == nil || force {
            if let fresh = await DailyHoroscopeService.fetch(sign: requestedSign, date: today) {
                guard key == readingKey, profile == ProfileStore.shared.profile, !Task.isCancelled else { return }
                reading = fresh
            }
        }
        guard key == readingKey, profile == ProfileStore.shared.profile, !Task.isCancelled else { return }
        loadFinished = true
        recordShownReading()
        // The widget, preload and existing morning reminder follow the same saved choice.
        WidgetBridge.save(profile: profile, sign: requestedSign, reading: reading, dateKey: today)
        await DailyReminders.reschedule(profile: profile)
        guard key == readingKey, profile == ProfileStore.shared.profile, !Task.isCancelled else { return }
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
            let tomorrowKey = DailyHoroscopeService.dateKey(tomorrow)
            if DailyHoroscopeService.cached(sign: requestedSign, date: tomorrowKey) == nil {
                _ = await DailyHoroscopeService.fetch(sign: requestedSign, date: tomorrowKey)
                guard !Task.isCancelled, key == readingKey, profile == ProfileStore.shared.profile else { return }
                await DailyReminders.reschedule(profile: profile)
            }
        }
    }
}

private struct TodayScrollOffset: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

/// Space, a hairline, space: the only thing between sections on Today.
struct SectionBreak: View {
    var body: some View {
        Hairline()
            .padding(.top, 40)
            .padding(.bottom, 32)
    }
}

/// The reader's curated portrait, with initials if a bundled image is unavailable.
struct Avatar: View {
    let name: String
    var size: CGFloat = 40
    var portraitID: String = ""

    var body: some View {
        Group {
            if let image = UIImage(named: AvatarCatalogBridge.resolvedID(portraitID)) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Text(initials(for: name))
                    .textStyle(.todayBody.size(15).weight(.semibold)).foregroundStyle(.ink)
            }
        }
            .frame(width: size, height: size).clipShape(Circle())
            .background(Color.card, in: Circle())
            .overlay(Circle().strokeBorder(Color.hairline, lineWidth: 1))
            .accessibilityLabel("Profile")
    }
}

/// The streak on Today: a small flame and the days kept, in a hairline capsule.
struct StreakMark: View {
    let days: Int

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "flame")
                .symbolVariant(days > 1 ? .fill : .none)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.gold)
            Text("\(days)")
                .textStyle(.todayBody.size(15).weight(.semibold))
                .foregroundStyle(.ink)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 12)
        .frame(height: 34)
        .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: 1))
        .contentShape(Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(days == 1 ? "1 day streak" : "\(days) day streak")
        .accessibilityHint("Opens Days in tune")
    }
}
