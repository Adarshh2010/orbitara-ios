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
    @State private var sky = LiveSkyModel()
    @State private var chartModel = ChartPageModel.live()
    private var chart: CastChart? { chartModel.current(for: profile).map(CastChart.init) }
    @State private var path: [ExploreRoute] = []
    @State private var openSign: SignSheetItem?
    @State private var openBigThree: BigThreeItem?
    @State private var minute = Date()
    @State private var paywall: PaywallView.Reason?
    @State private var wellness: WellnessPage?
    private enum WellnessPage: String, Identifiable {
        case orba, sound
        var id: String { rawValue }
    }

    private var userSign: String? {
        guard (1 ... 12).contains(profile.birthMonth), (1 ... 31).contains(profile.birthDay) else { return nil }
        return SunSign.name(month: profile.birthMonth, day: profile.birthDay)
    }

    private var upcoming: [CosmicEventsRepository.CelestialEvent] {
        CosmicEventsRepository.shared.displayEvents(limit: 24)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(SkyDates.long(minute).uppercased())
                        .textStyle(.todayCaption.size(11).weight(.medium).tracking(1.6))
                        .foregroundStyle(.inkMuted)
                        .padding(.horizontal, 20)

                    TonightSection(sky: sky, userSign: userSign, nextEvent: upcoming.first, eventCount: upcoming.count, path: $path)
                        .padding(.top, 18)

                    if let chart {
                        BigThreeRow(chart: chart) { openBigThree = BigThreeItem(start: $0) }
                            .padding(.top, 8)
                    }

                    ForEach(groups, id: \.title) { group in
                        ToolGroup(group: group)
                            .padding(.top, 40)
                    }

                    SectionTitle("The twelve signs")
                        .padding(.top, 44)
                    SignsRow(userSign: userSign,
                             moonSign: sky.bodies?.first { $0.id == "moon" }?.sign,
                             sunSign: sky.bodies?.first { $0.id == "sun" }?.sign) { openSign = SignSheetItem(name: $0) }
                        .padding(.top, 18)

                    LongReadsSection(sign: userSign, path: $path)
                        .padding(.top, 44)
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
            .refreshable { refresh() }
            .navigationDestination(for: ExploreRoute.self) { route in
                // Also set here: a page opened by a link can be pushed before Explore's first
                // page has ever been on screen.
                destination(route).appliesNavigationInset()
            }
            .sheet(item: $paywall) { PaywallView(reason: $0) }
            .fullScreenCover(item: $wellness) { page in
                switch page {
                case .orba: OrbaView { question in
                    wellness = nil
                    router.ask(question)
                }
                case .sound: SoundView()
                }
            }
            .sheet(item: $openSign) { item in
                SignSheet(name: item.name, isUserSign: item.name == userSign) { question in
                    openSign = nil
                    router.send(question, topic: nil)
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
                if let page = router.wellnessPage ?? DebugLaunch.page {
                    wellness = WellnessPage(rawValue: page)
                    router.wellnessPage = nil
                }
            }
            .onChange(of: router.tab) { _, tab in
                if tab != .explore {
                    wellness = nil
                    openSign = nil
                    openBigThree = nil
                    paywall = nil
                }
            }
            .onChange(of: router.wellnessPage) { _, page in
                guard let page else { return }
                wellness = WellnessPage(rawValue: page)
                router.wellnessPage = nil
            }
            .onChange(of: router.explorePage) { consumeExplorePage() }
            .onChange(of: router.skyEventID) { consumeSkyEvent() }
            .task { consumeSkyEvent() }
            .onChange(of: RemoteConfigStore.shared.revision) {
                if let wellness, !RemoteConfigStore.shared.isEnabled(wellness.rawValue) { self.wellness = nil }
            }
            .task(id: ChartProfileKey(profile: profile)) {
                await chartModel.load(profile)
                refresh()
            }
            .task {
                // The page follows the real sky: once a minute, on the minute.
                while !Task.isCancelled {
                    let wait = 60 - Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 60) + 0.05
                    try? await Task.sleep(for: .seconds(wait))
                    minute = Date()
                    refresh()
                }
            }
            .appliesNavigationInset()
        }
        .measuresNavigationInset()
    }

    private func refresh() {
        minute = Date()
        sky.refresh(profile: profile)
    }

    private func consumeExplorePage() {
        guard let page = router.explorePage else { return }
        router.explorePage = nil
        let route: ExploreRoute? = switch page {
        case "tarot": .tarot
        case "palm": .palm
        case "compatibility": .compatibility
        case "year2027": .year2027
        case "birthChart": .birthChart
        case "numerology": .numerology
        case "sky": .sky
        case "events": .events
        case "reads": .reads
        default: nil
        }
        if let route { path = [route] }
    }

    private func consumeSkyEvent() {
        guard let id = router.skyEventID else { return }
        router.skyEventID = nil
        guard CosmicEventsRepository.shared.findById(id: id) != nil else { return }
        wellness = nil; openSign = nil; openBigThree = nil; paywall = nil
        router.explorePage = nil; router.wellnessPage = nil
        path = [.event(id)]
    }

    // MARK: Tools

    private var groups: [ToolGroupModel] {
        [
            ToolGroupModel(title: "Your chart", tools: [
                Tool(title: "Birth chart", hint: "Your chart", figure: "cassiopeia") { path.append(.birthChart) },
                Tool(title: "Your 2027", hint: "Your year, month by month", figure: "lyra", featureKey: "forecast2027") { path.append(.year2027) },
            ]),
            ToolGroupModel(title: "Love and connection", tools: [
                Tool(title: "Compatibility", hint: "Love and friends", figure: "hounds", featureKey: "compatibility") { path.append(.compatibility) },
                Tool(title: "Intimacy", hint: "How you love", figure: "dove", isPro: true) {
                    if AccountState.shared.isPremium {
                        router.send("What is my biggest vulnerability in intimacy?", topic: "Love")
                    } else {
                        paywall = .intimacy
                    }
                },
            ]),
            ToolGroupModel(title: "Readings", tools: [
                Tool(title: "Palm reading", hint: "Your palm, traced", figure: "cygnus", featureKey: "palmistry") { path.append(.palm) },
                Tool(title: "Tarot", hint: "Draw a card", figure: "draco", featureKey: "tarot") { path.append(.tarot) },
                Tool(title: "Numerology", hint: "Your story in numbers", figure: "unicorn") { path.append(.numerology) },
            ]),
            ToolGroupModel(title: "Orbitara Wellness", wellness: true, tools: [
                Tool(title: "Journal", hint: "Write it down", figure: "pegasus", featureKey: "journal") { router.tab = .journal },
                Tool(title: "Orba", hint: "Set down one thought", figure: "dove", featureKey: "orba") { wellness = .orba },
                Tool(title: "Sound", hint: "A steady tone and a slow breath", figure: "lyra", featureKey: "sound") { wellness = .sound },
            ]),
        ].map { group in
            ToolGroupModel(title: group.title, wellness: group.wellness, tools: group.tools.filter { tool in
                guard let key = tool.featureKey else { return true }
                return RemoteConfigStore.shared.isEnabled(key) || (key == "forecast2027" && AccountState.shared.forecast2027Unlocked)
            })
        }.filter { !$0.tools.isEmpty }
    }

    // MARK: Pages

    @ViewBuilder
    private func destination(_ route: ExploreRoute) -> some View {
        switch route {
        case .sky:
            SkyNowPage(sky: sky, userSign: userSign, path: $path)
        case .planet(let id):
            PlanetPage(sky: sky, id: id, userSign: userSign) { router.send($0, topic: nil) }
        case .events:
            EventsPage(events: upcoming, path: $path)
        case .event(let id):
            if let event = CosmicEventsRepository.shared.findById(id: id) {
                EventPage(event: event) { router.send($0, topic: nil) }
            }
        case .read(let id):
            ReadablePage(id: id, path: $path)
        case .reads:
            ReadablesIndex(path: $path)
        case .birthChart:
            BirthChartPage(profile: profile) { router.send($0, topic: nil) }
        case .tarot:
            TarotView { router.send($0, topic: nil) }
        case .compatibility:
            CompatibilityView(profile: profile) { router.send($0, topic: "Love") }
        case .numerology:
            NumerologyPage(profile: profile) { router.send($0, topic: nil) }
        case .year2027:
            PersonalReportView(profile: profile, kind: .year2027)
        case .palm:
            PalmView(profile: profile) { router.ask($0) }
        }
    }
}

/// Every page Explore pushes.
enum ExploreRoute: Hashable {
    case sky, planet(String), events, event(String), read(String), reads, birthChart, tarot, numerology, compatibility, year2027, palm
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
            .textStyle(.ritual.size(22, lineHeight: 28))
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

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            Button {
                path.append(.sky)
            } label: {
                HStack(spacing: 22) {
                    OrbitRing(bodies: sky.bodies ?? [], ascendant: sky.ascendant, upNow: sky.upNow)
                        .frame(width: 136, height: 136)
                    VStack(alignment: .leading, spacing: 0) {
                        Mark(text: WesternSky.momentLabel(sky.now))
                        if let bodies = sky.bodies, !bodies.isEmpty {
                            ForEach(WesternSky.ordered(bodies).prefix(2)) { body in
                                Text("\(body.displayName) in \(body.sign)")
                                    .textStyle(.ritual.size(18, lineHeight: 26))
                                    .foregroundStyle(.ink)
                                    .lineLimit(1)
                            }
                            .padding(.top, 2)
                            if let moon = sky.moon {
                                Text(WesternSky.moonLine(moon))
                                    .textStyle(.todayCaption.size(12, lineHeight: 17))
                                    .foregroundStyle(.inkSecondary)
                            }
                            if sky.ascendant != nil {
                                Text(WesternSky.upNowLine(sky.upNow))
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
            .buttonStyle(.plain)

            Hairline()
            row(leading: Text("☿").textStyle(.ritual.size(18, lineHeight: 22))) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(sky.mercuryLine)
                        .textStyle(.ritual.size(16, lineHeight: 22))
                        .foregroundStyle(.ink)
                    Text("Tradition: Double-check travel, contracts and messages.")
                        .textStyle(.todayCaption.size(12, lineHeight: 16))
                        .italic()
                        .foregroundStyle(Color.gold.opacity(0.9))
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
                            .textStyle(.ritual.size(16, lineHeight: 22))
                            .foregroundStyle(.ink)
                            .lineLimit(1)
                        Spacer(minLength: 10)
                        Text(SkyDates.live(event, now: sky.now) + "  →")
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
        .buttonStyle(.plain)
    }
}

/// The zodiac as a ring turned to the reader's horizon at this minute: the rising sign at nine
/// o'clock, the horizon straight across, planets above it solid and below it faint. Before the
/// horizon is known, Aries sits at nine o'clock and every planet is solid (Android: OrbitRing).
struct OrbitRing: View {
    let bodies: [SkyBody]
    let ascendant: Double?
    let upNow: Set<String>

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
                let at = point(body.longitude, inner * 0.72)
                let glyph = Text(body.symbol)
                    .font(.system(size: body.id == "sun" || body.id == "moon" ? 13 : 11))
                    .foregroundStyle(ink.opacity(up ? 1 : 0.35))
                context.draw(glyph, at: at)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Big three

/// Sun, Moon and Rising across the page; each opens its own page in plain words.
private struct BigThreeRow: View {
    let chart: CastChart
    let onOpen: (Int) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Your big three").textStyle(.ritual.size(18, lineHeight: 24)).foregroundStyle(.ink)
                Spacer()
                Text("Western zodiac").textStyle(.todayCaption.size(11)).foregroundStyle(.inkMuted)
            }
            .padding(.top, 18)
            HStack(spacing: 0) {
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

    private var divider: some View {
        Rectangle().fill(Color.hairline).frame(width: 0.8).padding(.vertical, 4)
    }

    private func placement(_ label: String, _ value: String, index: Int?) -> some View {
        Button {
            if let index { onOpen(index) }
        } label: {
            VStack(spacing: 4) {
                Text(label.uppercased())
                    .textStyle(.todayCaption.size(10).weight(.medium).tracking(1.6))
                    .foregroundStyle(.inkMuted)
                Text(value)
                    .textStyle(.ritual.size(index == nil ? 15 : 21, lineHeight: 26))
                    .foregroundStyle(index == nil ? Color.inkMuted : Color.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(index == nil)
        .accessibilityLabel("\(label): \(value)")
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

private struct Tool {
    let title: String
    let hint: String
    let figure: String
    var featureKey: String? = nil
    var isPro = false
    let action: () -> Void

}

private struct ToolGroupModel {
    let title: String
    var wellness = false
    let tools: [Tool]
}

/// One group: its name, then the tools three to a row, each under its engraved figure.
private struct ToolGroup: View {
    let group: ToolGroupModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(group.title)
                .textStyle(.ritual.size(26, lineHeight: 32))
                .foregroundStyle(.ink)
                .padding(.horizontal, 20)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3), spacing: 26) {
                ForEach(group.tools, id: \.title) { tool in
                    ToolTile(tool: tool, breathe: group.wellness)
                }
            }
            .padding(.horizontal, 20)
        }
    }
}

private struct ToolTile: View {
    let tool: Tool
    let breathe: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var inhale = false

    var body: some View {
        Button(action: tool.action) {
            VStack(spacing: 0) {
                FeatureEngraving(name: tool.figure)
                    .scaleEffect(breathe && inhale ? 1.025 : 1)
                    .frame(maxWidth: .infinity)
                    .aspectRatio(1.1, contentMode: .fit)
                Text(tool.title)
                    .textStyle(.ritual.size(15, lineHeight: 20))
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .padding(.top, 12)
                if tool.isPro {
                    Text("Pro")
                        .textStyle(.todayCaption.size(11, lineHeight: 15))
                        .foregroundStyle(.inkMuted)
                        .padding(.top, 3)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.orbitaraPress)
        .accessibilityLabel(tool.title + ", " + tool.hint + (tool.isPro ? ", Pro" : ""))
        .onAppear {
            // Wellness breathes: a seven-second in and out, the pace of a slow breath.
            guard breathe, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.5).repeatForever(autoreverses: true)) { inhale = true }
        }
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
                                .textStyle(.ritual.size(15, lineHeight: 19))
                                .foregroundStyle(.ink)
                                .padding(.top, 8)
                            Text(mine ? "YOU" : moonHere ? "☽ Moon here now" : season ? "☉ In season" : sign.dateRange)
                                .textStyle(.todayCaption.size(10).weight(mine ? .semibold : .regular).tracking(mine ? 1.4 : 0))
                                .foregroundStyle(mine || moonHere || season ? Color.ink : Color.inkMuted)
                                .lineLimit(1)
                            if mine, moonHere || season {
                                Text(moonHere ? "☽ Moon here now" : "☉ In season")
                                    .textStyle(.todayCaption.size(10))
                                    .foregroundStyle(.ink)
                            }
                            if mine {
                                Rectangle().fill(Color.ink).frame(width: 22, height: 1).padding(.top, 4)
                            }
                        }
                        .frame(width: 96)
                    }
                    .buttonStyle(.orbitaraPress)
                    .accessibilityLabel(sign.name + (mine ? ", your sign" : ""))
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
            Text(value).textStyle(.ritual.size(18, lineHeight: 22)).foregroundStyle(.ink)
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

// MARK: - Long reads

/// Three long reads that change every day: the planet that rules the weekday, the reader's own
/// sign, and a house that turns with the date. In India the weekday carries its Sanskrit name.
private struct LongReadsSection: View {
    let sign: String?
    @Binding var path: [ExploreRoute]

    private struct TodaysRead: Hashable {
        let why: String
        let id: String
    }

    private var reads: [TodaysRead] {
        let now = Date()
        let calendar = Calendar(identifier: .gregorian)
        let weekday = calendar.component(.weekday, from: now)
        let (planet, day, vaar) = [
            1: ("sun", "Sunday", "Ravivar"), 2: ("moon", "Monday", "Somvar"), 3: ("mars", "Tuesday", "Mangalvar"),
            4: ("mercury", "Wednesday", "Budhvar"), 5: ("jupiter", "Thursday", "Guruvar"), 6: ("venus", "Friday", "Shukravar"),
            7: ("saturn", "Saturday", "Shanivar"),
        ][weekday] ?? ("sun", "Sunday", "Ravivar")
        let inIndia = TimeZone.current.identifier == "Asia/Kolkata" || TimeZone.current.identifier == "Asia/Calcutta"
        let dayOfYear = calendar.ordinality(of: .day, in: .year, for: now) ?? 1
        let readables = Readables.shared
        var out: [TodaysRead] = []
        if let page = readables.get(id: "planet_\(planet)") {
            out.append(TodaysRead(why: inIndia ? "\(day), \(vaar): \(page.shortName)'s day" : "\(day) is \(page.shortName)'s day", id: page.id))
        }
        if let id = readables.signId(sign: sign) { out.append(TodaysRead(why: "Your sign", id: id)) }
        if let id = readables.houseId(house: Int32(dayOfYear % 12 + 1)) { out.append(TodaysRead(why: "House of the day", id: id)) }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle("Long reads")
            VStack(spacing: 0) {
                Hairline()
                ForEach(reads, id: \.self) { read in
                    if let page = Readables.shared.get(id: read.id) {
                        Button {
                            path.append(.read(read.id))
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 5) {
                                    Eyebrow(read.why, color: .inkMuted)
                                    Text(page.title).textStyle(.ritual.size(21, lineHeight: 26)).foregroundStyle(.ink)
                                }
                                Spacer()
                                Text("\(page.minutes) min").textStyle(.todayCaption).foregroundStyle(.inkMuted)
                            }
                            .padding(.vertical, 15)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Hairline()
                    }
                }
                Button {
                    path.append(.reads)
                } label: {
                    Text("Every long read")
                        .textStyle(.todayCaption.size(14))
                        .foregroundStyle(.gold)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
        }
    }
}
