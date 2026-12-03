import Combine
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
    @State private var sunReading: (day: String, sign: String, value: DailyReading)?
    @State private var moon: (plan: TodayMoonPlan, sky: LocalMoonSky)?
    @State private var moonZone = Self.readingTimeZone
    @State private var selection = DailyReadingSelectionStore.shared
    @State private var chartModel = ChartPageModel.live()
    @State private var loadFinished = false
    @State private var loadID = UUID()
    @State private var moonHistory: MoonNights?
    @State private var today = DebugLaunch.readingPreviewDate ?? .now
    @State private var previewBasis = "SUN"
    @State private var compactProgress: CGFloat = 0
    @State private var skyTension: String?
    @State private var notice: (text: String, ask: String)?

    private static var readingTimeZone: TimeZone {
        if DebugLaunch.readingPreviewDate != nil, let zone = TimeZone(identifier: "Asia/Kolkata") { return zone }
        return .current
    }

    private var sunSign: String { chartModel.current(for: profile)?.sun ?? SunSign.name(profile: profile) }
    private var chartReady: Bool { chartModel.current(for: profile) != nil || chartModel.hasFailed(for: profile) }
    private var firstName: String { profile.name.split(separator: " ").first.map(String.init) ?? "" }
    private var choice: DailyReadingChoice? {
        let basis = DebugLaunch.readingPreviewDate == nil ? selection.saved : previewBasis
        return DailyReadingChoiceBridge.resolve(saved: basis, sun: sunSign, chart: chartModel.current(for: profile))
    }
    private var readingReady: Bool { chartReady }
    private var eveningMoon: LocalMoonSky? { moon?.plan == moonPlan ? moon?.sky : nil }
    private var colophonLine: String {
        var facts: [String] = []
        if let ageDays = eveningMoon?.ageDays { facts.append(MoonPhaseCopy.shared.nextPhaseLine(ageDays: ageDays)) }
        facts.append("A new reading tomorrow")
        return facts.joined(separator: "  ·  ")
    }
    private var sign: String { choice?.sign ?? sunSign }
    private var dateKey: String { DailyHoroscopeService.dateKey(today, zone: moonZone) }
    private var readingKey: String { "\(AuthService.shared.accountKey):\(dateKey):\(choice?.requested ?? "SUN"):\(readingReady ? sign : "waiting-chart")" }
    private struct LoadKey: Equatable { let profile: UserProfile; let reading: String }
    private struct NoticeKey: Equatable { let profile: UserProfile; let day: String; let sun: String }
    private var displayedReading: DailyReading? {
        profile == ProfileStore.shared.profile && readingOwner == AuthService.shared.accountKey && readingDate == dateKey && readingSign == sign && readingReady ? reading : nil
    }
    private var dailyPicks: DailyReading? {
        guard profile == ProfileStore.shared.profile, readingReady else { return nil }
        if sign == sunSign { return displayedReading?.isPublished == true ? displayedReading : nil }
        guard let sunReading, sunReading.day == dateKey, sunReading.sign == sunSign else { return nil }
        return sunReading.value
    }
    private var moonPlan: TodayMoonPlan {
        TodayMoonPlan(now: today, zone: moonZone, horizon: SkyHorizon.reference(for: moonZone))
    }

    /// The reader's own sign on this account's first open here, then a different engraving each
    /// launch, as Android's SkyRotation decides it.
    private var topPlate: SkyPlate { SkyRotation.today(sign: SkyPlate.forSign(sign)) }

    /// A reader who came for love and has not added anyone yet meets the person card straight
    /// under the reading; everyone else finds it further down.
    private var personFirst: Bool {
        YourPersonStore.shared.current == nil && ReaderFocus.primary(profile.coreFocus) == .love
    }

    var body: some View {
        let reading = displayedReading
        let picks = dailyPicks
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
                            .frame(maxWidth: 680).frame(maxWidth: .infinity)
                            .padding(.top, 20)

                        VStack(alignment: .leading, spacing: 0) {
                            if let announcement = RemoteConfigStore.shared.announcement {
                                AnnouncementCard(announcement: announcement).padding(.bottom, 28)
                            }
                            if let choice {
                                ReadingSignPicker(choice: choice, loading: !readingReady) { basis in
                                    if DebugLaunch.readingPreviewDate != nil { previewBasis = basis }
                                    else { selection.select(basis) }
                                }
                                    .padding(.bottom, 24)
                            }
                            HoroscopeCardView(signName: sign, isSun: choice?.selected == "SUN", reading: reading, picks: picks, day: dateKey, profile: profile,
                                  choice: choice, personal: notice?.text, moonWindow: moonWindow(reading),
                                  onAskWhy: AuthService.shared.isSignedIn ? notice.map { n in { router.askDraft(n.ask) } } : nil,
                                  risingLocked: choice?.selected == "RISING" && !AccountPresentation.shared.isPremium).id(readingKey)
                            if reading?.isGeneralGuidance == true {
                                Button(loadFinished ? "Check for today’s forecast" : "Checking for today’s forecast…") {
                                    Task { await load() }
                                }
                                .textStyle(.todayCaption).tint(.gold).frame(minHeight: 44)
                                .disabled(!loadFinished)
                            }
                            if let reading, reading.isPublished {
                                if let picks {
                                    ShareCardButton(input: ShareCardInput(kind: .day, sign: sign, title: TodayText.headline(reading), date: today.formatted(.dateTime.day().month(.wide)),
                                        provenance: reading.why.isEmpty ? [] : [reading.why], embrace: picks.embrace, release: picks.release,
                                        colour: picks.luckyColor, focus: reading.focus, dayKey: dateKey), title: "My day, in one card").tint(.gold).padding(.top, 12)
                                } else {
                                    Button(loadFinished ? "Check for your daily picks" : "Loading your Sun picks…") {
                                        Task { await load() }
                                    }
                                    .textStyle(.todayCaption).tint(.gold).frame(minHeight: 44)
                                    .disabled(!loadFinished)
                                }
                                ShareCardButton(input: ShareCardInput(kind: .reading, name: profile.name, sign: sign, title: "\(sign) today", body: reading.text,
                                    provenance: reading.why.isEmpty ? [] : [reading.why]), title: "Make a reading card").tint(.gold)
                                ReadingTextShareButton(text: "Today · \(sign)\n\n\(reading.headline)\n\n\(reading.text)\n\nOrbitara", title: "Share today’s reading")
                                .tint(.gold).padding(.top, 12)
                            }
                            Hairline().padding(.top, 22)
                            SectionBreak()
                            // The season of life this is: Saturn and Jupiter, with their real dates.
                            YourChaptersView(profile: profile, onAsk: { router.askDraft($0) })
                            SectionBreak()
                            GoFurtherRow(isPro: AccountPresentation.shared.isPremium)
                            if personFirst {
                                SectionBreak()
                                TodayPersonCard(yourSign: sunSign) { router.askDraft($0, topic: "Love") }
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
                            if !personFirst {
                                SectionBreak()
                                TodayPersonCard(yourSign: sunSign) { router.askDraft($0, topic: "Love") }
                            }
                            ReadingTimelineView(sign: sign, today: dateKey).padding(.top, 32)
                            SectionBreak()
                            moonSection.id("moon")
                            SectionBreak()
                            QuestionCardView(profile: profile, date: today, timeZone: moonZone,
                                isPremium: AccountPresentation.shared.isPremium).id("questions")
                            SectionBreak()
                            NavigationLink("Put today's reading on your home screen") { WidgetGuideView() }
                                .textStyle(.todayBody).tint(.gold).frame(minHeight: 44)
                            // The proof comes last, after everything the reader came for.
                            let chart = chartModel.current(for: profile)
                            ObservatorySignature(surface: .today, calculation: chart?.calculation, chartNote: chart?.note)
                                .padding(.top, 6)
                        }
                        .padding(.horizontal, 24)
                        .padding(.top, 28)
                        .frame(maxWidth: 680).frame(maxWidth: .infinity)

                        // The page closes like a printed one instead of running out into blank canvas.
                        PageEnd(title: firstName.isEmpty ? "That's your day." : "That's your day, \(firstName).",
                                line: colophonLine)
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
                .refreshable { await RemoteConfigStore.shared.refresh(force: true); await load() }
                .task {
                    if let section = router.homeSection {
                        withAnimation(OrbitaraMotion.animation(.deliberate, reduced: reduceMotion)) { proxy.scrollTo(section, anchor: .top) }
                        router.homeSection = nil
                    } else if let section = DebugLaunch.scrollTo {
                        do { try await Task.sleep(for: .seconds(2)) } catch { return }
                        guard router.homeSection == nil else { return }
                        withAnimation(OrbitaraMotion.animation(.deliberate, reduced: reduceMotion)) { proxy.scrollTo(section, anchor: .top) }
                    }
                }
                .onChange(of: router.homeSection) { _, section in
                    guard let section else { return }
                    withAnimation(OrbitaraMotion.animation(.deliberate, reduced: reduceMotion)) { proxy.scrollTo(section, anchor: .top) }
                    router.homeSection = nil
                }
                }
            }
            .overlay(alignment: .top) { compactBar }
            .background { HomeOfferHost(profile: profile) }
            .toolbar(.hidden, for: .navigationBar)
            .fullScreenCover(item: $moonHistory) { MoonNightsView(nights: $0, onAsk: router.ask) }
            .appliesNavigationInset()
        }
        .measuresNavigationInset()
        .task(id: ChartProfileKey(profile: profile)) {
            await chartModel.load(profile)
            if DebugLaunch.page == "moonHistory", !Task.isCancelled { openMoonHistory() }
        }
        .task(id: moonPlan) {
            let plan = moonPlan
            if let evening = plan.evening(nightsAgo: 0) {
                moon = (plan, plan.sky(at: evening))
            }
        }
        .task(id: NoticeKey(profile: profile, day: dateKey, sun: sunSign)) { await loadNotice() }
        .task(id: LoadKey(profile: profile, reading: readingKey)) {
            skyTension = SkyTension.shared.today(jd: PlanetaryTransitEngine.shared.julianDay(epochMs: Int64(Date().timeIntervalSince1970 * 1000)))
            if DebugLaunch.readingPreviewDate == nil { StreakStore.shared.checkIn() }
            await load()
        }
        .onChange(of: router.tab) { _, tab in
            if tab != .home { moonHistory = nil }
            else { recordShownReading(); retryIncompleteReading() }
        }
        .onChange(of: ProfileStore.shared.lease) { moonHistory = nil }
        .onChange(of: reading) { recordShownReading() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                today = DebugLaunch.readingPreviewDate ?? .now
                moonZone = Self.readingTimeZone
                if ReadingRecordStore.shared.loadFailed { ReadingRecordStore.shared.reload() }
                recordShownReading()
                if router.tab == .home { retryIncompleteReading() }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)
            .merge(with: NotificationCenter.default.publisher(for: .NSCalendarDayChanged))) { _ in
            today = DebugLaunch.readingPreviewDate ?? .now
            moonZone = Self.readingTimeZone
        }
    }

    // MARK: Header

    private var compactBar: some View {
        Text("Today")
            .textStyle(.todayBody.weight(.semibold))
            .foregroundStyle(.ink)
            // The paper closes over the greeting first, then the title arrives on it.
            .opacity(min(max((compactProgress - 0.5) * 2, 0), 1))
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Color.canvas.opacity(min(compactProgress * 2, 1)).ignoresSafeArea(edges: .top))
            .overlay(alignment: .bottom) { Hairline().opacity(compactProgress) }
            .allowsHitTesting(false)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHidden(compactProgress < 0.95)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                CelestialThemeSwitch(width: 56, height: 30)
                    .frame(maxWidth: .infinity, alignment: .leading)
                NavigationLink {
                    StreakView()
                } label: {
                    StreakMark(days: StreakPresentation.current,
                        recoverable: AdminPreviewStore.shared.isActive ? 0 : StreakStore.shared.recoveryOffer()?.days ?? 0,
                        needsRestoreCheck: !AdminPreviewStore.shared.isActive && StreakStore.shared.needsRestoreCheck)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.orbitaraRowPress)
                Button { router.tab = .profile } label: { Avatar(name: profile.name, portraitID: profile.avatarId).frame(width: 44, height: 44) }
                    .buttonStyle(.orbitaraRowPress)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 20)

            VStack(alignment: .leading, spacing: 8) {
                Eyebrow(dateLine(), color: .inkMuted)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(greeting)
                        .textStyle(.heroHeadline.size(27, lineHeight: 32))
                        .foregroundStyle(.ink)
                    if AccountPresentation.shared.isPremium { ProBadge(size: 20) }
                }
                .accessibilityElement(children: .combine)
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

    private func dateLine(includeWeekday: Bool = true) -> String {
        let f = DateFormatter()
        f.timeZone = moonZone
        f.setLocalizedDateFormatFromTemplate(includeWeekday ? "EEEE MMMM d" : "MMMM d")
        return f.string(from: today)
    }

    // MARK: Moon

    private var moonSection: some View {
        MoonCardView(sky: eveningMoon, onAsk: router.ask, onHistory: openMoonHistory)
    }

    private func openMoonHistory() {
        guard profile == ProfileStore.shared.profile else { return }
        moonHistory = MoonNights(plan: moonPlan, tonight: eveningMoon)
    }

    // MARK: The reader's own chart today

    private func loadNotice() async {
        let day = dateKey, zone = moonZone.identifier, sun = sunSign, name = firstName
        let rising = ReaderRising.sign(for: profile)
        let found = await Task.detached { () -> (text: String, ask: String)? in
            let sky = YourSkyBridge.shared
            let solar = rising < 0
            guard let n = solar ? sky.solarNotice(sunSign: sun, isoDate: day, zoneId: zone)
                : sky.notice(risingSign: Int32(rising), isoDate: day, zoneId: zone) else { return nil }
            return (sky.paragraph(notice: n, firstName: name, isoDate: day, solar: solar), n.ask)
        }.value
        guard !Task.isCancelled else { return }
        notice = found
    }

    /// "In Virgo until 4:12 PM tomorrow, then Libra.", when the reading rests on the Moon there.
    private func moonWindow(_ reading: DailyReading?) -> String? {
        guard let reading, !reading.isGeneralGuidance, let stay = MoonStay.current(),
              reading.why.range(of: "Moon in \(stay.sign)", options: .caseInsensitive) != nil else { return nil }
        return "In \(stay.sign) \(MoonStay.untilPhrase(stay.leaves)), then \(stay.nextSign)."
    }

    // MARK: Loading

    private func recordShownReading() {
        guard DebugLaunch.readingPreviewDate == nil,
              router.tab == .home, scenePhase == .active, profile == ProfileStore.shared.profile, readingOwner == AuthService.shared.accountKey,
              readingDate == dateKey, readingSign == sign, readingReady,
              let reading, reading.isPublished else { return }
        Telemetry.shared.record(.feature(.dailyCard), owner: readingOwner)
        ReadingRecordStore.shared.record(KeptReading(dateKey: dateKey, headline: TodayText.headline(reading),
            text: TodayText.paragraphs(reading.text).joined(separator: "\n\n")), expectedAccount: readingOwner)
    }

    private func retryIncompleteReading() {
        guard loadFinished, let reading = displayedReading, reading.isGeneralGuidance || dailyPicks == nil else { return }
        Task { await load() }
    }

    /// Starts from the phone's cache, so a returning reader sees today's reading on the first
    /// frame; then the shared reading from the backend; then tomorrow's, so the card turns over at
    /// local midnight with nothing to wait for.
    private func load() async {
        guard !Task.isCancelled else { return }
        guard readingReady, profile == ProfileStore.shared.profile else { reading = nil; loadFinished = false; return }
        let day = dateKey
        let requestedSign = sign
        let sun = sunSign
        let key = readingKey
        let retained = displayedReading
        let id = UUID()
        loadID = id
        func isCurrent() -> Bool {
            id == loadID && key == readingKey && profile == ProfileStore.shared.profile && !Task.isCancelled
        }
        loadFinished = false
        readingOwner = AuthService.shared.accountKey
        readingDate = day
        readingSign = requestedSign
        #if DEBUG
        if DebugLaunch.readingPreviewDate != nil {
            reading = requestedSign == "Capricorn" ? try? JSONDecoder().decode(DailyReading.self, from: Data("""
                {
                  "headline": "Leave the morning open",
                  "text": "If someone asks about Saturday plans before you’ve even had tea, give yourself a minute to answer. With the Moon in Aries, it’s easy to say yes quickly and find your morning suddenly spoken for.\\n\\nPick one thing you’d like to do at your own pace. Give it the first hour, then see what else fits.",
                  "why": "The Moon moves through your fourth house, bringing home and family into focus.",
                  "todo": "Leave the first hour of your morning unplanned.",
                  "focus": "room at home",
                  "mood": "Calm",
                  "luckyNumber": 4,
                  "luckyColor": "Sage",
                  "embrace": ["Slow breakfast", "Open window", "Short walk"],
                  "release": ["Group chats", "Late coffee"],
                  "scores": {"relationship": 0.62, "career": 0.44, "finances": 0.51, "health": 0.58, "mind": 0.7}
                }
                """.utf8)) : generalReading(sign: requestedSign)
            loadFinished = true
            return
        }
        #endif
        reading = DailyHoroscopeService.cached(sign: requestedSign, date: day) ?? retained
        let cachedSun = requestedSign == sun ? nil : DailyHoroscopeService.cached(sign: sun, date: day)
        if let cachedSun { sunReading = (day, sun, cachedSun) }
        let needsSun = requestedSign != sun && cachedSun == nil
        async let freshSun = needsSun ? DailyHoroscopeService.fetch(sign: sun, date: day, timeout: 9) : nil
        if reading?.isPublished != true {
            let fresh = await DailyHoroscopeService.fetch(sign: requestedSign, date: day, timeout: 9)
            guard isCurrent() else { return }
            if let fresh { reading = fresh }
            else if reading?.isPublished != true { reading = generalReading(sign: requestedSign) }
        }
        guard isCurrent() else { return }
        recordShownReading()
        // The other lenses (Moon, Rising) are fetched as soon as Today opens, not when their tab is
        // tapped, so switching to either shows the reading at once (as on Android).
        let others = Set((choice?.options ?? []).compactMap(\.sign)).subtracting([requestedSign, sun])
        for other in others where DailyHoroscopeService.cached(sign: other, date: day) == nil {
            Task { _ = await DailyHoroscopeService.fetch(sign: other, date: day, timeout: 9) }
        }
        let refreshedSun = await freshSun
        guard isCurrent() else { return }
        if let refreshedSun { sunReading = (day, sun, refreshedSun) }
        loadFinished = true
        // The widget, preload and existing morning reminder follow the same saved choice.
        WidgetBridge.save(profile: profile, sign: requestedSign, reading: reading, picks: dailyPicks, dateKey: day)
        await DailyReminders.reschedule(profile: profile)
        guard isCurrent() else { return }
        if let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: .now) {
            let tomorrowKey = DailyHoroscopeService.dateKey(tomorrow)
            if DailyHoroscopeService.cached(sign: requestedSign, date: tomorrowKey) == nil {
                _ = await DailyHoroscopeService.fetch(sign: requestedSign, date: tomorrowKey)
                guard isCurrent() else { return }
                await DailyReminders.reschedule(profile: profile)
            }
        }
    }

    private func generalReading(sign: String) -> DailyReading {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = moonZone
        let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: today) ?? today
        let ordinal = calendar.ordinality(of: .day, in: .year, for: today) ?? 1
        let fallback = MoonDayReadings.shared.fallback(sign: sign,
            atMs: Int64(noon.timeIntervalSince1970 * 1_000), dayOfYear: Int32(ordinal))
        return DailyReading(guidanceHeadline: fallback.headline, text: fallback.text, why: fallback.why, todo: fallback.todo)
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
    let recoverable: Int
    let needsRestoreCheck: Bool

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "flame")
                .symbolVariant(days > 1 ? .fill : .none)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.gold)
            Text(needsRestoreCheck ? "Check restore" : recoverable > 0 ? "Restore \(recoverable)" : "\(days)")
                .textStyle(.todayBody.size(15).weight(.semibold))
                .foregroundStyle(needsRestoreCheck || recoverable > 0 ? Color.gold : Color.ink)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 12)
        .frame(height: 34)
        .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: 1))
        .contentShape(Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(needsRestoreCheck ? "Check your streak restore" : recoverable > 0 ? "Restore your \(recoverable) day streak"
            : days == 1 ? "1 day streak" : "\(days) day streak")
        .accessibilityHint("Opens Days in tune")
    }
}
