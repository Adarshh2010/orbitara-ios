import OrbitaraCore
import SwiftUI
import UIKit

/// Explore (Android: ui/explore/ExploreScreen.kt), built the iPhone way: a large title, the
/// sky tonight, the reader's big three, the tools under their engraved figures, the twelve signs
/// and today's long reads. Every deeper page is pushed (swipe back to return); signs and the big
/// three open as sheets.
struct ExploreView: View {
    let profile: UserProfile

    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @State private var sky = LiveSkyModel()
    @State private var chartModel = ChartPageModel.live()
    private var chart: CastChart? { chartModel.current(for: profile).map(CastChart.init) }
    @State private var path: [ExploreRoute] = []
    @State private var openSign: SignSheetItem?
    @State private var openBigThree: BigThreeItem?
    @State private var minute = Date()
    @State private var paywall: PaywallView.Reason?
    @State private var wellness: WellnessPage?
    @State private var showPausedWellness = false
    @State private var guide: GuidePresentation?
    @State private var showGuide = false
    @State private var openToolAfterGuide = false

    private struct GuidePresentation {
        let tool: ExploreTool
        let session: ProfileSessionLease
    }

    private enum WellnessPage: String, Identifiable {
        case orba, sound
        var id: String { rawValue }
        var tool: ExploreTool { self == .orba ? .orba : .sound }
    }

    private var userSign: String? {
        guard (1 ... 12).contains(profile.birthMonth), (1 ... 31).contains(profile.birthDay) else { return nil }
        return chartModel.current(for: profile)?.sun ?? SunSign.name(profile: profile)
    }

    private var upcoming: [CosmicEventsRepository.CelestialEvent] {
        CosmicEventsRepository.shared.displayEvents(limit: 24)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    TabPageTitle("Explore")
                        .padding(.horizontal, 20)
                        .padding(.top, 4)
                    Text(SkyDates.long(minute).uppercased())
                        .textStyle(.todayCaption.size(11).weight(.medium).tracking(1.6))
                        .foregroundStyle(.inkMuted)
                        .padding(.horizontal, 20)
                        .padding(.top, 4)

                    TonightSection(sky: sky, userSign: userSign, nextEvent: upcoming.first, eventCount: upcoming.count, path: $path)
                        .padding(.top, 18)

                    if let chart {
                        BigThreeRow(chart: chart, onOpen: { openBigThree = BigThreeItem(start: $0) },
                            onEdit: { path.append(.editProfile) })
                            .padding(.top, 8)
                    }

                    YourSkySection(path: $path)
                        .padding(.top, 36)

                    ForEach(groups, id: \.title) { group in
                        ToolGroup(group: group, onOpen: openTool, onInfo: showToolGuide)
                            .padding(.top, 40)
                    }

                    SectionTitle("The twelve signs")
                        .padding(.top, 44)
                    SignsRow(userSign: userSign,
                             moonSign: sky.bodies?.first { $0.id == "moon" }?.sign,
                             sunSign: sky.bodies?.first { $0.id == "sun" }?.sign) { openSign = SignSheetItem(name: $0) }
                        .padding(.top, 18)

                    LibraryDiscoverySection(profile: profile, chart: chartModel.current(for: profile), path: $path)
                        .padding(.top, 44)
                    PageEnd().padding(.top, 56)
                }
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .background {
                ZStack {
                    Color.canvas
                    EngravedSky(plate: SkyRotation.forSlot("explore_top"), placement: .headerStart, intensity: 0.5)
                    LowerSky(plate: SkyRotation.forSlot("explore_foot", pool: SkyRotation.companions), placement: .footerEnd, intensity: 0.4)
                }
                .ignoresSafeArea()
            }
            .navigationTitle("Explore")
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { refresh() }
            .navigationDestination(for: ExploreRoute.self) { route in
                // Also set here: a page opened by a link can be pushed before Explore's first
                // page has ever been on screen.
                destination(route).appliesNavigationInset()
            }
            .sheet(item: $paywall) { PaywallView(reason: $0) }
            .sheet(isPresented: $showGuide, onDismiss: finishGuide) {
                if let guide {
                    ExploreFeatureGuide(
                        tool: guide.tool,
                        canOpen: isAvailable(guide.tool),
                        hasPro: AccountPresentation.shared.isPremium,
                        onOpen: {
                            guard showGuide, ProfileStore.shared.isCurrent(guide.session),
                                  router.tab == .explore, isAvailable(guide.tool) else { return }
                            openToolAfterGuide = true
                            showGuide = false
                        },
                        onClose: cancelGuide
                    )
                }
            }
            .alert("Feature paused", isPresented: $showPausedWellness) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("This feature is taking a short pause. Please check back soon.")
            }
            .fullScreenCover(item: $wellness) { page in
                switch page {
                case .orba: OrbaView { question in
                    wellness = nil
                    router.askDraft(question)
                }
                case .sound: SoundView()
                }
            }
            .sheet(item: $openSign) { item in
                SignSheet(name: item.name, isUserSign: item.name == userSign) { question in
                    openSign = nil
                    router.askDraft(question)
                }
            }
            .sheet(item: $openBigThree) { item in
                if let chart {
                    BigThreeSheet(chart: chart, start: item.start) {
                        openBigThree = nil
                        path.append(.birthChart)
                    }
                }
            }
            .task {
                consumeExplorePage()
                consumeWellnessPage(fallback: DebugLaunch.page)
                #if DEBUG
                // `-orbitaraTab explore -orbitaraPage paywall` opens Pro, for the App Store review screenshot.
                if DebugLaunch.page == "paywall" { paywall = .general }
                #endif
            }
            .onChange(of: router.tab) { _, tab in
                if tab == .explore {
                    consumeWellnessPage()
                    consumeDailyLoopStory()
                } else {
                    wellness = nil
                    showPausedWellness = false
                    openSign = nil
                    openBigThree = nil
                    paywall = nil
                    cancelGuide()
                }
            }
            .onChange(of: router.wellnessPage) { consumeWellnessPage() }
            .onChange(of: ProfileStore.shared.lease) { cancelGuide() }
            .onChange(of: router.explorePage) { consumeExplorePage() }
            .onChange(of: router.skyEventID) { consumeSkyEvent() }
            .task { consumeSkyEvent() }
            .onChange(of: router.dailyLoopReadID, initial: true) { consumeDailyLoopRead() }
            .onChange(of: router.dailyLoopStory, initial: true) { consumeDailyLoopStory() }
            .onChange(of: RemoteConfigStore.shared.revision) {
                if let wellness, !isAvailable(wellness.tool) { self.wellness = nil }
            }
            .task(id: ChartProfileKey(profile: profile)) {
                await chartModel.load(profile)
                consumeDailyLoopStory()
            }
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                refresh()
                while !Task.isCancelled {
                    let wait = 60 - Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 60) + 0.05
                    do { try await Task.sleep(for: .seconds(wait)) } catch { return }
                    guard !Task.isCancelled else { return }
                    refresh()
                }
            }
            .appliesNavigationInset()
        }
        .measuresNavigationInset()
        .fullPageNavigation(!path.isEmpty || wellness != nil || guide != nil)
    }

    private func refresh() {
        sky.refresh()
        minute = sky.now
    }

    private func consumeExplorePage() {
        guard let page = router.explorePage else { return }
        router.explorePage = nil
        let route: ExploreRoute? = switch page {
        case "tarot": .tarot
        case "palm": .palm
        case "compatibility": .compatibility
        case "dailyMatch": YourPersonStore.shared.current == nil ? .compatibility : .yourPerson
        case "yourPerson": .yourPerson
        case "year2027": .year2027
        case "birthChart": .birthChart
        case "chartStudio": .chartStudio
        case "numerology": .numerology
        case "sky": .sky
        case "events": .events
        case "reads": .reads
        case "skyAhead": .skyAhead
        case "week": .yourWeek
        case "moonRitual": .moonRitual
        default: nil
        }
        if let route {
            closeExploreOverlays()
            path = [route]
        }
    }

    private func consumeWellnessPage(fallback: String? = nil) {
        guard router.tab == .explore, let rawPage = router.wellnessPage ?? fallback else { return }
        if guide != nil {
            cancelGuide()
            return
        }
        router.wellnessPage = nil
        guard let page = WellnessPage(rawValue: rawPage) else { return }
        guard isAvailable(page.tool) else {
            showPausedWellness = true
            return
        }
        closeExploreOverlays()
        showPausedWellness = false
        wellness = page
    }

    private func consumeSkyEvent() {
        guard let id = router.skyEventID else { return }
        router.skyEventID = nil
        closeExploreOverlays()
        router.explorePage = nil; router.wellnessPage = nil
        path = CosmicEventsRepository.shared.findById(id: id) == nil ? [.events] : [.event(id)]
    }

    private func consumeDailyLoopRead() {
        guard let id = router.dailyLoopReadID else { return }
        router.dailyLoopReadID = nil
        guard Readables.shared.get(id: id) != nil else { return }
        closeExploreOverlays()
        path = [.read(id)]
    }

    private func closeExploreOverlays() {
        cancelGuide()
        wellness = nil
        openSign = nil
        openBigThree = nil
        paywall = nil
    }

    private func consumeDailyLoopStory() {
        guard router.tab == .explore, case .signStory(let point, let sign) = router.dailyLoopStory else { return }
        if guide != nil {
            cancelGuide()
            return
        }
        guard let chart else { return }
        router.dailyLoopStory = nil
        let index: Int
        switch point {
        case .sun:
            guard chart.sun == sign else { return }
            index = 0
        case .moon:
            guard chart.moon == sign else { return }
            index = 1
        case .rising:
            guard chart.rising == sign else { return }
            index = chart.moon == "—" ? 1 : 2
        }
        path = []
        openBigThree = BigThreeItem(start: index)
    }

    // MARK: Tools

    private var groups: [ToolGroupModel] {
        [
            ToolGroupModel(title: "Your chart", tools: [.birthChart, .year2027, .numerology]),
            ToolGroupModel(title: "Love and connection", tools: [.compatibility, .yourPerson, .intimacy]),
            ToolGroupModel(title: "Readings", tools: [.palm, .tarot, .library]),
            ToolGroupModel(title: "Orbitara Wellness", wellness: true, tools: [.journal, .orba, .sound]),
        ].map { group in
            ToolGroupModel(title: group.title, wellness: group.wellness, tools: group.tools.filter(isAvailable))
        }.filter { !$0.tools.isEmpty }
    }

    private func isAvailable(_ tool: ExploreTool) -> Bool {
        guard let key = tool.featureKey else { return true }
        return RemoteConfigStore.shared.isEnabled(key)
            || (tool == .year2027 && AccountPresentation.shared.forecast2027Unlocked)
    }

    private func showToolGuide(_ tool: ExploreTool) {
        guard guide == nil, router.tab == .explore, isAvailable(tool) else { return }
        guide = GuidePresentation(tool: tool, session: ProfileStore.shared.lease)
        showGuide = true
    }

    private func cancelGuide() {
        openToolAfterGuide = false
        showGuide = false
    }

    private func finishGuide() {
        let selection = guide
        let shouldOpen = openToolAfterGuide
        guide = nil
        openToolAfterGuide = false
        guard router.tab == .explore else { return }
        if router.wellnessPage != nil {
            consumeWellnessPage()
            return
        }
        if router.dailyLoopStory != nil {
            consumeDailyLoopStory()
            return
        }
        guard shouldOpen, let selection, ProfileStore.shared.isCurrent(selection.session) else { return }
        openTool(selection.tool, fromGuide: true)
    }

    private func openTool(_ tool: ExploreTool) {
        openTool(tool, fromGuide: false)
    }

    private func openTool(_ tool: ExploreTool, fromGuide: Bool) {
        guard guide == nil, router.tab == .explore, isAvailable(tool) else { return }
        switch tool {
        case .birthChart: path.append(.birthChart)
        case .year2027: path.append(.year2027)
        case .numerology: path.append(.numerology)
        case .compatibility: path.append(.compatibility)
        case .yourPerson: path.append(.yourPerson)
        case .intimacy:
            // Every adult can read the questions; asking one is part of Pro. Under 18 the page
            // is an 18+ notice.
            path.append(.intimacy)
        case .palm: path.append(.palm)
        case .tarot: path.append(.tarot)
        case .library: path.append(.reads)
        case .journal: router.tab = .journal
        case .orba: wellness = .orba
        case .sound: wellness = .sound
        }
    }

    // MARK: Pages

    @ViewBuilder
    private func destination(_ route: ExploreRoute) -> some View {
        switch route {
        case .skyAhead:
            SkyAheadPage(profile: profile, onAsk: router.askDraft)
        case .yourWeek:
            YourWeekPage(profile: profile, onPractice: { router.wellnessPage = $0; consumeWellnessPage() },
                         onWrite: { router.writeAbout($0) }, onAsk: router.askDraft)
        case .moonRitual:
            MoonRitualPage(profile: profile, onPractice: { router.wellnessPage = $0; consumeWellnessPage() },
                           onWrite: { router.writeAbout($0) })
        case .intimacy:
            if profile.isAdult {
                IntimacyPage { question in
                    if AccountPresentation.shared.isPremium { router.send(question, topic: "Intimacy") }
                    else { paywall = .intimacy }
                }
            } else {
                IntimacyAgeGate()
            }
        case .sky:
            SkyNowPage(sky: sky, userSign: userSign, path: $path)
        case .planet(let id):
            PlanetPage(sky: sky, id: id, userSign: userSign, profile: profile, onAsk: router.askDraft)
        case .events:
            EventsPage(events: upcoming, path: $path)
        case .event(let id):
            if let event = CosmicEventsRepository.shared.findById(id: id) {
                EventPage(event: event, onAsk: router.askDraft)
            }
        case .read(let id):
            ReadablePage(id: id, path: $path, onAsk: router.askDraft)
        case .reads:
            ReadablesIndex(path: $path)
        case .readingPath(let id):
            LibraryPathView(id: id)
        case .editProfile:
            EditProfileView(profile: profile)
        case .birthChart:
            BirthChartPage(profile: profile, onAsk: router.askDraft)
        case .chartStudio:
            ChartStudioView(profile: profile, mode: .poster)
        case .tarot:
            TarotView(onAsk: router.askDraft)
        case .compatibility:
            CompatibilityEntry(profile: profile, mode: .match)
        case .yourPerson:
            CompatibilityView(profile: profile) { router.askDraft($0, topic: "Love") }
        case .numerology:
            NumerologyPage(profile: profile)
        case .year2027:
            PersonalReportView(profile: profile, kind: .year2027)
        case .palm:
            PalmView(profile: profile) { router.ask($0) }
        }
    }
}

/// Every page Explore pushes.
enum ExploreRoute: Hashable {
    case sky, planet(String), events, event(String), read(String), reads, readingPath(String), birthChart, chartStudio, tarot, numerology, compatibility, yourPerson, year2027, palm, editProfile, intimacy, skyAhead, yourWeek, moonRitual
}

private struct SignSheetItem: Identifiable {
    let name: String
    var id: String { name }
}

private struct BigThreeItem: Identifiable {
    let start: Int
    var id: Int { start }
}

/// A plain section label in the serif, as Explore's labels are on Android.
struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .textStyle(.editorialTitle.size(22, lineHeight: 28))
            .foregroundStyle(.ink)
            .padding(.horizontal, 20)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Small tracked caps for status words ("Now", "New", "Pro"): ink, never a colour.
struct Mark: View {
    let text: String
    var strong = false

    var body: some View {
        Text(text.uppercased())
            .textStyle(.todayCaption.size(10).weight(.semibold).tracking(1.4))
            .foregroundStyle(strong ? Color.ink : Color.inkMuted)
    }
}

// MARK: - Tonight

/// The orbit ring of where the planets really are, the two brightest lines of the sky, the Moon,
/// Mercury, where the Moon falls for the reader, and the next sky event (Android: TonightCard).
private struct TonightSection: View {
    let sky: LiveSkyModel
    let userSign: String?
    let nextEvent: CosmicEventsRepository.CelestialEvent?
    let eventCount: Int
    @Binding var path: [ExploreRoute]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            Button {
                path.append(.sky)
            } label: {
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 18))
                    : AnyLayout(HStackLayout(spacing: 22))
                layout {
                    OrbitRing(bodies: sky.bodies ?? [], ascendant: sky.ascendant, upNow: sky.upNow)
                        .frame(width: 148, height: 148)
                    VStack(alignment: .leading, spacing: 0) {
                        Mark(text: WesternSky.momentLabel(sky.now))
                        if let bodies = sky.bodies, !bodies.isEmpty {
                            ForEach(WesternSky.ordered(bodies).prefix(2)) { body in
                                Text("\(body.displayName) in \(body.sign)")
                                    .textStyle(.editorialTitle.size(18, lineHeight: 26))
                                    .foregroundStyle(.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.top, 2)
                            if let moon = sky.moon {
                                Text(WesternSky.moonLine(moon, now: sky.now, zone: sky.zone))
                                    .textStyle(.todayCaption.size(12, lineHeight: 17))
                                    .foregroundStyle(.inkSecondary)
                            }
                            if let line = WesternSky.upNowLine(sky.upNow) {
                                Text(line)
                                    .textStyle(.todayCaption.size(12, lineHeight: 17))
                                    .foregroundStyle(.inkSecondary)
                                    .padding(.top, 2)
                            }
                            HStack(spacing: 4) {
                                Text("All planets")
                                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                            }
                            .textStyle(.todayCaption.size(13))
                            .foregroundStyle(.inkSecondary)
                            .padding(.top, 8)
                        } else {
                            SkeletonLines(lines: 3, lineHeight: 16)
                                .padding(.top, 8)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 22)
                .contentShape(Rectangle())
            }
            .buttonStyle(.orbitaraRowPress)

            Hairline()
            row(leading: Text("☿").textStyle(.ritual.size(18, lineHeight: 22))) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(sky.mercuryLine)
                        .textStyle(.ritual.size(16, lineHeight: 22))
                        .foregroundStyle(.ink)
                }
            } action: {
                if let rx = CosmicEventsRepository.shared.allEvents.first(where: { $0.type == .retrograde && $0.title.hasPrefix("Mercury") && $0.isUpcoming }) {
                    path.append(.event(rx.id))
                } else {
                    path.append(.sky)
                }
            }

            if let moonSign = sky.bodies?.first(where: { $0.id == "moon" })?.sign,
               let line = WesternSky.forYouLine(body: "Moon", sign: moonSign, userSign: userSign) {
                Hairline()
                row(leading: Text("FOR YOU").textStyle(.todayCaption.size(10).weight(.semibold).tracking(1.4))) {
                    Text(line)
                        .textStyle(.ritual.size(16, lineHeight: 23))
                        .foregroundStyle(.ink)
                } action: {
                    path.append(.planet("moon"))
                }
            }

            if let event = nextEvent {
                Hairline()
                row(leading: Text(SkyDates.short(SkyDates.date(event.date)).uppercased())
                    .textStyle(.todayCaption.size(11).weight(.medium).tracking(1.2))
                    .foregroundStyle(.inkMuted)) {
                    HStack {
                        Text(event.title)
                            .textStyle(.editorialTitle.size(16, lineHeight: 22))
                            .foregroundStyle(.ink)
                            .lineLimit(1)
                        Spacer(minLength: 10)
                        Text(SkyDates.live(event, now: sky.now))
                            .textStyle(.todayCaption.size(12))
                            .foregroundStyle(.inkMuted)
                    }
                } action: {
                    path.append(.events)
                }
                .accessibilityLabel("Next in the sky: \(event.title). \(eventCount) events coming up.")
            }
            Hairline()
        }
        .padding(.horizontal, 20)
    }

    private func row<Leading: View, Content: View>(leading: Leading, @ViewBuilder content: () -> Content, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 0) {
                leading
                    .foregroundStyle(.ink)
                    .frame(width: 58, alignment: .leading)
                    .padding(.top, 3)
                content()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 15)
            .contentShape(Rectangle())
        }
        .buttonStyle(.orbitaraRowPress)
    }
}

/// The zodiac as a ring turned to the reader's horizon at this minute: the rising sign at nine
/// o'clock, the horizon straight across, planets above it solid and below it faint. Before the
/// horizon is known, Aries sits at nine o'clock and every planet is solid (Android: OrbitRing).
struct OrbitRing: View {
    let bodies: [SkyBody]
    let ascendant: Double?
    let upNow: Set<String>
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var settled = 0.0

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let outer = min(size.width, size.height) / 2 - 1
            let inner = outer * 0.74
            let start = ascendant ?? 0
            let ink = Color.ink
            let hair = Color.hairline

            func point(_ longitude: Double, _ radius: CGFloat) -> CGPoint {
                let theta = (180 + (longitude - start)) * .pi / 180
                return CGPoint(x: center.x + radius * cos(theta), y: center.y - radius * sin(theta))
            }

            context.stroke(Path(ellipseIn: CGRect(x: center.x - outer, y: center.y - outer, width: outer * 2, height: outer * 2)), with: .color(hair), lineWidth: 0.8)
            context.stroke(Path(ellipseIn: CGRect(x: center.x - inner, y: center.y - inner, width: inner * 2, height: inner * 2)), with: .color(hair), lineWidth: 0.8)
            for sign in 0 ..< 12 {
                var tick = Path()
                tick.move(to: point(Double(sign) * 30, inner))
                tick.addLine(to: point(Double(sign) * 30, outer))
                context.stroke(tick, with: .color(hair), lineWidth: 0.6)
                let glyph = Text(["♈︎", "♉︎", "♊︎", "♋︎", "♌︎", "♍︎", "♎︎", "♏︎", "♐︎", "♑︎", "♒︎", "♓︎"][sign])
                    .font(.system(size: 8))
                    .foregroundStyle(Color.inkMuted)
                context.draw(glyph, at: point(Double(sign) * 30 + 15, (outer + inner) / 2))
            }
            if ascendant != nil {
                var horizon = Path()
                horizon.move(to: CGPoint(x: center.x - outer, y: center.y))
                horizon.addLine(to: CGPoint(x: center.x + outer, y: center.y))
                context.stroke(horizon, with: .color(Color.gold.opacity(0.6)), style: StrokeStyle(lineWidth: 0.8, dash: [2, 3]))
            }
            for body in bodies where WesternSky.visible.contains(body.id) {
                let up = ascendant == nil || upNow.contains(body.id)
                let on = point(body.longitude, inner)
                context.fill(Path(ellipseIn: CGRect(x: on.x - 1.6, y: on.y - 1.6, width: 3.2, height: 3.2)), with: .color(ink.opacity(up ? 1 : 0.35)))
            }
        }
        .overlay { planets }
        .accessibilityHidden(true)
        .onAppear { arrive() }
        .onChange(of: bodies.isEmpty) { arrive() }
    }

    private func arrive() {
        guard !bodies.isEmpty else { return }
        withAnimation(reduceMotion ? nil : .timingCurve(0.16, 1, 0.3, 1, duration: 1.8)) { settled = 1 }
    }

    /// The planets themselves at their true places: they sweep in from the horizon once. Below the
    /// horizon they are dim. Bodies that crowd the same degrees step inward, one behind the other.
    private var planets: some View {
        GeometryReader { geo in
            let shown = bodies.filter { WesternSky.visible.contains($0.id) }
            let inner = (min(geo.size.width, geo.size.height) / 2 - 1) * 0.74
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, body in
                let crowd = shown.prefix(index).filter { abs(((($0.longitude - body.longitude + 540).truncatingRemainder(dividingBy: 360)) - 180)) < 13 }.count
                let lit = ascendant == nil || upNow.contains(body.id)
                SkyThumb(id: body.id, size: body.id == "sun" || body.id == "moon" ? 18 : 15, still: true)
                    .modifier(RingPlace(longitude: body.longitude - (ascendant ?? 0), radius: inner * max(0.82 - 0.27 * CGFloat(crowd), 0.28),
                                        center: CGPoint(x: geo.size.width / 2, y: geo.size.height / 2), settled: settled))
                    .opacity(settled * (lit ? 1 : 0.4))
            }
        }
    }
}

/// A place on the ring; it travels along the ring, not across it.
private struct RingPlace: ViewModifier, Animatable {
    let longitude: Double
    let radius: CGFloat
    let center: CGPoint
    var settled: Double
    var animatableData: Double { get { settled } set { settled = newValue } }

    func body(content: Content) -> some View {
        let turned = longitude.truncatingRemainder(dividingBy: 360)
        let a = (180 + (turned < 0 ? turned + 360 : turned) * settled) * .pi / 180
        content.position(x: center.x + radius * cos(a), y: center.y - radius * sin(a))
    }
}

// MARK: - Big three

/// Sun, Moon and Rising across the page; each opens its own page in plain words.
private struct BigThreeRow: View {
    let chart: CastChart
    let onOpen: (Int) -> Void
    let onEdit: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 0) {
            let headingLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout())
            headingLayout {
                Text("Your big three").textStyle(.editorialTitle.size(18, lineHeight: 24)).foregroundStyle(.ink)
                if !dynamicTypeSize.isAccessibilitySize { Spacer() }
            }
            .padding(.top, 18)
            let placementLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(spacing: 0))
            placementLayout {
                placement("Sun", chart.sun, index: 0)
                divider
                placement("Moon", chart.moon == "—" ? "Add birth details" : chart.moon, index: chart.moon == "—" ? nil : 1)
                divider
                placement("Rising", chart.rising ?? "Add birth time", index: chart.rising == nil ? nil : 2)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 18)
            .accessibilityElement(children: .contain)
            Hairline()
        }
        .padding(.horizontal, 20)
    }

    @ViewBuilder private var divider: some View {
        if dynamicTypeSize.isAccessibilitySize { Hairline() }
        else { Rectangle().fill(Color.hairline).frame(width: 0.8).padding(.vertical, 4) }
    }

    private func placement(_ label: String, _ value: String, index: Int?) -> some View {
        Button {
            if let index { onOpen(index) } else { onEdit() }
        } label: {
            VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .center, spacing: 4) {
                Text(label.uppercased())
                    .textStyle(.todayCaption.size(10).weight(.medium).tracking(1.6))
                    .foregroundStyle(.inkMuted)
                Text(value)
                    .textStyle(.editorialTitle.size(index == nil ? 15 : 21, lineHeight: 26))
                    .foregroundStyle(index == nil ? Color.inkMuted : Color.ink)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .center)
            .contentShape(Rectangle())
        }
        .buttonStyle(.orbitaraRowPress)
        .accessibilityLabel("\(label): \(value)")
        .accessibilityHint(index == nil ? "Opens your birth details" : "Opens your \(label) reading")
    }
}

/// The big three as swipeable pages: the placement, one line the reader recognises, a short
/// paragraph and three moments from ordinary life (Android: BigThreeDialog, SignReadings).
private struct BigThreeSheet: View {
    let chart: CastChart
    @State var start: Int
    let onWholeChart: () -> Void

    @Environment(\.dismiss) private var dismiss

    private var points: [(SignReadings.Point, String)] {
        [(.sun, chart.sun), chart.moon == "—" ? nil : (.moon, chart.moon), chart.rising.map { (.rising, $0) }].compactMap { $0 }
    }

    var body: some View {
        NavigationStack {
            TabView(selection: $start) {
                ForEach(Array(points.enumerated()), id: \.offset) { index, item in
                    ScrollView {
                        page(item.0, item.1)
                            .padding(24)
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle("Your big three")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                PrimaryPill("See your whole chart", action: onWholeChart)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 8)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func page(_ point: SignReadings.Point, _ sign: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow("\(point.label) · \(point.meaning)")
            Text(sign)
                .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 40, lineHeight: 44, tracking: -0.4))
                .foregroundStyle(.ink)
                .padding(.top, 8)
            if let note = chart.birthNote {
                Text(note).textStyle(.todayCaption).foregroundStyle(.inkMuted).padding(.top, 8)
            }
            if let reading = SignReadings.shared.of(point: point, sign: sign) {
                Text(reading.line)
                    .textStyle(.ritual.size(22, lineHeight: 29))
                    .foregroundStyle(.ink)
                    .padding(.top, 18)
                if point == .moon, let birthMoon = BirthMoon(chart: chart) { BirthMoonRow(moon: birthMoon) }
                if point == .moon, let star = ReaderRising.birthStar(for: ProfileStore.shared.profile) {
                    BirthStarReading(star: star, rule: BirthMoon(chart: chart) == nil).padding(.top, 20)
                }
                Text(reading.body)
                    .textStyle(.todayBody)
                    .foregroundStyle(.inkSecondary)
                    .padding(.top, 14)
                Eyebrow("In real life", color: .inkMuted)
                    .padding(.top, 26)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(reading.inLife, id: \.self) { moment in
                        Text(moment)
                            .textStyle(.todayBody)
                            .foregroundStyle(.ink)
                            .padding(.vertical, 12)
                        Hairline()
                    }
                }
                .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 60)
    }
}

// MARK: - Tools

private struct ToolGroupModel {
    let title: String
    var wellness = false
    let tools: [ExploreTool]
}

/// One group: its name, then the tools three to a row, each under its engraved figure.
private struct ToolGroup: View {
    let group: ToolGroupModel
    let onOpen: (ExploreTool) -> Void
    let onInfo: (ExploreTool) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let column = GridItem(.flexible(), spacing: 14, alignment: .top)
        let count = dynamicTypeSize.isAccessibilitySize ? 1 : dynamicTypeSize >= .xxLarge ? 2 : 3
        VStack(alignment: .leading, spacing: 16) {
            Text(group.title)
                .textStyle(.editorialTitle.size(26, lineHeight: 32))
                .foregroundStyle(.ink)
                .padding(.horizontal, 20)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Array(repeating: column, count: count), spacing: 18) {
                ForEach(group.tools) { tool in
                    ToolTile(tool: tool, breathe: group.wellness, onOpen: { onOpen(tool) }, onInfo: { onInfo(tool) })
                }
            }
            .padding(.horizontal, 20)
        }
    }
}

private struct ToolTile: View {
    let tool: ExploreTool
    let breathe: Bool
    let onOpen: () -> Void
    let onInfo: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var inhale = false

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(spacing: 4))
            : AnyLayout(VStackLayout(spacing: 0))
        layout {
            openButton
            Button(action: onInfo) {
                Image(systemName: "info.circle")
                    .font(.system(size: 18))
                    .foregroundStyle(.inkSecondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.orbitaraRowPress)
            .accessibilityLabel("About \(tool.card.title)")
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 3.5).repeatForever(autoreverses: true), value: inhale)
        .task(id: reduceMotion) { inhale = breathe && !reduceMotion }
    }

    private var openButton: some View {
        let card = tool.card
        return Button(action: onOpen) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(HStackLayout(alignment: .center, spacing: 16))
                : AnyLayout(VStackLayout(spacing: 0))
            layout {
                FeatureEngraving(name: card.figure)
                    .scaleEffect(breathe && inhale && !reduceMotion ? 1.025 : 1)
                    .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? 72 : .infinity)
                    .aspectRatio(1.1, contentMode: .fit)
                    // Pro sits on the figure in small gold caps, as on Ask's Intimacy tab; under
                    // the caption it floated a line below the others (as on Android).
                    .overlay(alignment: .topTrailing) {
                        if tool.isPro, !dynamicTypeSize.isAccessibilitySize {
                            Text("PRO").textStyle(.eyebrow).foregroundStyle(.gold).padding(.top, 2).padding(.trailing, 4)
                        }
                    }
                    .accessibilityHidden(true)
                VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .center, spacing: 3) {
                    Text(card.title)
                        .textStyle(.editorialTitle.size(15, lineHeight: 20))
                        .foregroundStyle(.ink)
                        .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .center)
                        .fixedSize(horizontal: false, vertical: true)
                    if tool.isPro, dynamicTypeSize.isAccessibilitySize {
                        Text("PRO").textStyle(.eyebrow).foregroundStyle(.gold)
                    }
                }
                .padding(.top, dynamicTypeSize.isAccessibilitySize ? 0 : 12)
                .frame(maxWidth: .infinity, alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .center)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.orbitaraPress)
        .accessibilityLabel(card.title + ", " + card.hint + (tool.isPro ? ", Pro" : ""))
    }
}

/// An engraved figure from Hevelius's atlas, printed in ivory at night and sepia by day,
/// standing on its caption like a print on a museum wall.
struct FeatureEngraving: View {
    let name: String

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        Group {
            if let image = Self.image(name, dark: dark) {
                Image(uiImage: image)
                    .resizable()
                    .renderingMode(.template)
                    .scaledToFit()
                    .foregroundStyle(dark ? Color(red: 0.93, green: 0.89, blue: 0.82) : Color(red: 0.29, green: 0.22, blue: 0.16))
                    .opacity(dark ? 0.9 : 0.92)
            } else {
                Color.clear
            }
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private static var cache: [String: UIImage] = [:]

    static func image(_ name: String, dark: Bool) -> UIImage? {
        let file = dark ? "engraving_\(name)" : "engraving_\(name)_ink"
        if let cached = cache[file] { return cached }
        guard let path = Bundle.main.path(forResource: file, ofType: "webp"),
              let image = UIImage(contentsOfFile: path)?.withRenderingMode(.alwaysTemplate)
        else { return nil }
        cache[file] = image
        return image
    }
}

// MARK: - The twelve signs

/// The reader's own sign first, then the rest in order, each under its figure.
private struct SignsRow: View {
    let userSign: String?
    let moonSign: String?
    let sunSign: String?
    let onOpen: (String) -> Void
    @ScaledMetric(relativeTo: .body) private var signWidth: CGFloat = 96

    private var order: [ZodiacSign] {
        let signs = ZodiacDataKt.zodiacSigns
        guard let mine = signs.firstIndex(where: { $0.name.caseInsensitiveCompare(userSign ?? "") == .orderedSame }) else { return signs }
        return [signs[mine]] + signs.enumerated().filter { $0.offset != mine }.map(\.element)
    }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(order, id: \.name) { sign in
                    let mine = sign.name.caseInsensitiveCompare(userSign ?? "") == .orderedSame
                    let moonHere = sign.name.caseInsensitiveCompare(moonSign ?? "") == .orderedSame
                    let season = sign.name.caseInsensitiveCompare(sunSign ?? "") == .orderedSame
                    Button {
                        onOpen(sign.name)
                    } label: {
                        VStack(spacing: 2) {
                            FeatureEngraving(name: sign.name.lowercased())
                                .frame(width: 96, height: 87)
                            Text(sign.name)
                                .textStyle(.editorialTitle.size(15, lineHeight: 19))
                                .foregroundStyle(.ink)
                                .padding(.top, 8)
                            Text(mine ? "YOU" : moonHere ? "☽ Moon here now" : season ? "☉ In season" : sign.dateRange)
                                .textStyle(.todayCaption.size(10).weight(mine ? .semibold : .regular).tracking(mine ? 1.4 : 0))
                                .foregroundStyle(mine || moonHere || season ? Color.ink : Color.inkMuted)
                                .fixedSize(horizontal: false, vertical: true)
                            if mine, moonHere || season {
                                Text(moonHere ? "☽ Moon here now" : "☉ In season")
                                    .textStyle(.todayCaption.size(10))
                                    .foregroundStyle(.ink)
                            }
                            if mine {
                                Rectangle().fill(Color.ink).frame(width: 22, height: 1).padding(.top, 4)
                            }
                        }
                        .frame(width: min(signWidth, 260))
                    }
                    .buttonStyle(.orbitaraPress)
                    .accessibilityLabel(sign.name + (mine ? ", your sign" : ""))
                    .accessibilityValue([sign.dateRange, moonHere ? "Moon here now" : "", season ? "In season" : ""].filter { !$0.isEmpty }.joined(separator: ", "))
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
    }
}

/// One sign in a sheet: dates, element, mode, ruler, personality, life theme, and a question to
/// ask about it (Android: ZodiacDetailSheet).
private struct SignSheet: View {
    let name: String
    let isUserSign: Bool
    let onAsk: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    private var sign: ZodiacSign? { ZodiacDataKt.zodiacSigns.first { $0.name == name } }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let sign {
                    VStack(alignment: .leading, spacing: 0) {
                        FeatureEngraving(name: sign.name.lowercased())
                            .frame(height: 150)
                            .frame(maxWidth: .infinity)
                        Eyebrow(isUserSign ? "Your Western sign" : "Western sign")
                            .padding(.top, 18)
                        Text(sign.name)
                            .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 40, lineHeight: 44, tracking: -0.4))
                            .foregroundStyle(.ink)
                            .padding(.top, 6)
                        Text(sign.dateRange)
                            .textStyle(.todayBody)
                            .foregroundStyle(.inkSecondary)
                        HStack(spacing: 0) {
                            fact("Element", sign.element)
                            if let mode = Self.modality(sign.name) { fact("Mode", mode) }
                            if let ruler = Self.ruler(sign.name) { fact("Ruler", ruler) }
                        }
                        .padding(.vertical, 20)
                        Hairline()
                        section("Personality", sign.personality)
                        section("Life theme", sign.lifeTheme)
                        if !sign.careers.isEmpty {
                            section("Often drawn to", sign.careers.joined(separator: ", "))
                        }
                        PrimaryPill("Ask about \(sign.name)") {
                            onAsk("What is \(sign.name) like as a Sun sign, and how might it show up in my life?")
                        }
                        .padding(.top, 28)
                    }
                    .padding(24)
                }
            }
            .background(Color.canvas.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Eyebrow(label, color: .inkMuted)
            Text(value).textStyle(.editorialTitle.size(18, lineHeight: 22)).foregroundStyle(.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func section(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Eyebrow(title, color: .inkMuted)
            Text(body).textStyle(.todayBody).foregroundStyle(.ink)
        }
        .padding(.top, 22)
    }

    static func ruler(_ sign: String) -> String? {
        switch sign.lowercased() {
        case "aries": "Mars"
        case "taurus": "Venus"
        case "gemini": "Mercury"
        case "cancer": "Moon"
        case "leo": "Sun"
        case "virgo": "Mercury"
        case "libra": "Venus"
        case "scorpio": "Mars, Pluto"
        case "sagittarius": "Jupiter"
        case "capricorn": "Saturn"
        case "aquarius": "Saturn, Uranus"
        case "pisces": "Jupiter, Neptune"
        default: nil
        }
    }

    static func modality(_ sign: String) -> String? {
        switch sign.lowercased() {
        case "aries", "cancer", "libra", "capricorn": "Cardinal"
        case "taurus", "leo", "scorpio", "aquarius": "Fixed"
        case "gemini", "virgo", "sagittarius", "pisces": "Mutable"
        default: nil
        }
    }
}
