import OrbitaraCore
import SwiftUI

/// Native grouped-list styling on Orbitara's paper: card rows, hairline separators, the
/// canvas behind.
extension View {
    func orbitaraList() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Color.canvas.ignoresSafeArea())
            .listRowBackground(Color.card)
            .tint(.gold)
    }
}

// MARK: - The sky now

/// The live sky as an almanac prints it: symbol, body, sign and degree, with a scale of the sign
/// under each (Android: SkyNowCard). Tap a planet to read what it means.
struct SkyNowPage: View {
    let sky: LiveSkyModel
    let userSign: String?
    @Binding var path: [ExploreRoute]

    var body: some View {
        let ordered = WesternSky.ordered(sky.bodies ?? [])
        List {
            Section {
                ForEach(ordered.filter { WesternSky.visible.contains($0.id) }) { body in
                    row(body)
                }
            }
            let nodes = ordered.filter { !WesternSky.visible.contains($0.id) }
            if !nodes.isEmpty {
                Section("The nodes") {
                    ForEach(nodes) { row($0) }
                }
            }
        }
        .listStyle(.insetGrouped)
        .orbitaraList()
        .navigationTitle("The sky now")
        .navigationBarTitleDisplayMode(.large)
    }

    private func row(_ body: SkyBody) -> some View {
        NavigationLink(value: ExploreRoute.planet(body.id)) {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    // The body itself, small; the nodes are points in the sky, so they keep a sign.
                    ZStack {
                        if hasSkyBody(body.id) { SkyThumb(id: body.id, size: 26) }
                        else { Text(body.symbol).textStyle(.ritual.size(18, lineHeight: 21)) }
                    }
                    .frame(width: 30, height: 30)
                    Text(body.displayName)
                        .textStyle(.todayBody.size(16).weight(.medium))
                    Spacer()
                    if body.showsRetrograde { Mark(text: "Rx") }
                    Text("\(body.sign)  \(body.degree)°")
                        .textStyle(.todayBody.size(15))
                        .foregroundStyle(.inkSecondary)
                        .monospacedDigit()
                }
                .foregroundStyle(.ink)
                SignScale(fraction: body.longitude.truncatingRemainder(dividingBy: 30) / 30)
                    .frame(height: 6)
                    .padding(.leading, 40)
            }
            .padding(.vertical, 4)
        }
        .accessibilityLabel("\(body.displayName) in \(body.sign), \(body.degree) degrees" + (body.showsRetrograde ? ", retrograde" : ""))
    }
}

/// An almanac scale of one sign, 0° to 30°: a hairline, ticks every 10°, and a gold mark at the
/// body's own degree, settling in once when the page opens.
private struct SignScale: View {
    let fraction: Double
    @State private var shown = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Canvas { context, size in
            let y = size.height / 2
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y))
            line.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(line, with: .color(.hairline), lineWidth: 0.8)
            for t in 0 ... 3 {
                let x = size.width * CGFloat(t) / 3
                var tick = Path()
                tick.move(to: CGPoint(x: x, y: y - 2.5))
                tick.addLine(to: CGPoint(x: x, y: y + 2.5))
                context.stroke(tick, with: .color(.hairline), lineWidth: 0.8)
            }
            let x = size.width * (reduceMotion ? fraction : shown)
            var travelled = Path()
            travelled.move(to: CGPoint(x: 0, y: y))
            travelled.addLine(to: CGPoint(x: x, y: y))
            context.stroke(travelled, with: .color(Color.gold.opacity(0.55)), lineWidth: 1.2)
            context.fill(Path(ellipseIn: CGRect(x: x - 2.6, y: y - 2.6, width: 5.2, height: 5.2)), with: .color(.gold))
        }
        .onChange(of: fraction, initial: true) { _, value in
            withAnimation(OrbitaraMotion.animation(.standard, reduced: reduceMotion)) { shown = value }
        }
        .accessibilityHidden(true)
    }
}

/// One planet at a time, as a page to read; swipe sideways for the next (Android: PlanetSheet).
struct PlanetPage: View {
    let sky: LiveSkyModel
    let id: String
    let userSign: String?
    let profile: UserProfile
    let onAsk: (String) -> Void
    @State private var chosen: String?

    var body: some View {
        let bodies = WesternSky.ordered(sky.bodies ?? [])
        if bodies.contains(where: { $0.id == id }) {
            TabView(selection: Binding(get: { chosen ?? id }, set: { chosen = $0 })) {
                ForEach(Array(bodies.enumerated()), id: \.element.id) { index, body in
                    PlanetReading(sky: sky, id: body.id, position: "\(index + 1) of \(bodies.count)",
                                  userSign: userSign, profile: profile, onAsk: onAsk)
                        .tag(body.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(bodies.first { $0.id == chosen ?? id }?.displayName ?? "")
            .navigationBarTitleDisplayMode(.inline)
        } else {
            ContentUnavailableView("The sky couldn't be worked out just now.", systemImage: "moon.stars")
        }
    }
}

/// Where one planet is, what it means in plain words, a line of astronomy, whether it is up, and a
/// question to ask.
private struct PlanetReading: View {
    let sky: LiveSkyModel
    let id: String
    let position: String
    let userSign: String?
    let profile: UserProfile
    let onAsk: (String) -> Void

    /// From the rising sign when there is a birth time; otherwise from the Sun sign.
    private func house(_ body: SkyBody) -> Int? {
        let rising = ReaderRising.sign(for: profile)
        if rising >= 0, let ayanamsa = Optional(PlanetaryTransitEngine.shared.ayanamsaAt(jd: PlanetaryTransitEngine.shared.julianDay(epochMs: Int64(sky.now.timeIntervalSince1970 * 1000)))) {
            let sign = Int(SkyAheadBridge.shared.signOf(siderealLongitude: body.longitude - ayanamsa))
            return Int(PlanetHouses.shared.house(planetSign: Int32(sign), risingSign: Int32(rising)))
        }
        return userSign.flatMap { WesternSky.house(from: $0, to: body.sign) }
    }

    var body: some View {
        if let body = sky.bodies?.first(where: { $0.id == id }) {
            let house = house(body)
            List {
                Section {
                    VStack(spacing: 6) {
                        if hasSkyBody(body.id) {
                            // A swipe to the next planet turns this one under the finger.
                            GeometryReader { geo in
                                let frame = geo.frame(in: .global)
                                let width = max(frame.width, 1)
                                SkyBodyPicture(id: body.id, nudge: -Double((frame.midX - UIScreen.main.bounds.width / 2) / width) * 0.35)
                            }
                            .frame(height: 248)
                        }
                        else { Text(body.symbol).textStyle(.ritual.size(44, lineHeight: 48)) }
                        Text(body.displayName).textStyle(.heroHeadline.size(40, lineHeight: 46)).padding(.top, 12)
                        Text("In \(body.sign)  ·  \(body.degree)°" + (body.showsRetrograde ? "  ·  retrograde" : ""))
                            .textStyle(.ritual.size(21, lineHeight: 28))
                            .foregroundStyle(.inkSecondary)
                    }
                    .foregroundStyle(.ink)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    Text(WesternSky.story(body))
                        .textStyle(.todayReading)
                        .foregroundStyle(.ink)
                }
                Section {
                    // The reader's own house first: what this planet is doing in their life now.
                    if let house, let impact = PlanetHouses.shared.meaning(planetId: body.id, house: Int32(house)) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("In your \(WesternSky.ordinal(house)) house").textStyle(.todayCaption).foregroundStyle(.inkMuted)
                            Text(impact).textStyle(.todayBody.size(15, lineHeight: 24))
                        }
                    }
                    if let city = sky.horizonLabel, sky.upNow.contains(body.id) {
                        LabeledContent("Above the horizon", value: "Near \(city)")
                    }
                    if let astronomy = WesternSky.astronomy(body.id) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Astronomy").textStyle(.todayCaption).foregroundStyle(.inkMuted)
                            Text(astronomy).textStyle(.todayBody.size(15))
                        }
                    }
                }
                Section {
                    if let id = Readables.shared.planetId(planet: body.id), let guide = Readables.shared.get(id: id) {
                        NavigationLink("The story of \(guide.shortName) · \(guide.minutes) min read", value: ExploreRoute.read(id))
                    }
                    Button("Ask about \(body.displayName)") {
                        onAsk("What does \(body.displayName) in \(house.map { "my \(WesternSky.ordinal($0)) house" } ?? body.sign) mean for me right now?")
                    }
                    .textStyle(.todayBody.weight(.semibold))
                }
                Text(position).textStyle(.todayCaption.size(12)).foregroundStyle(.inkMuted)
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            .listStyle(.insetGrouped)
            .orbitaraList()
        }
    }
}

// MARK: - Events

/// Every upcoming sky event, newest status first (Android: EventsList in the events sheet).
struct EventsPage: View {
    let events: [CosmicEventsRepository.CelestialEvent]
    @Binding var path: [ExploreRoute]

    var body: some View {
        List {
            ForEach(events, id: \.id) { event in
                NavigationLink(value: ExploreRoute.event(event.id)) {
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        DateBlock(date: SkyDates.date(event.date))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(event.title).textStyle(.editorialTitle.size(21, lineHeight: 26)).foregroundStyle(.ink)
                            if !event.subtitle.isEmpty {
                                Text(event.subtitle).textStyle(.todayCaption.size(13)).foregroundStyle(.inkSecondary).lineLimit(2)
                            }
                            Text(SkyDates.when(event))
                                .textStyle(.todayCaption.size(12))
                                .foregroundStyle(event.isActive ? Color.ink : Color.inkMuted)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .listStyle(.insetGrouped)
        .orbitaraList()
        .navigationTitle("Coming up in the sky")
        .navigationBarTitleDisplayMode(.large)
        .overlay {
            if events.isEmpty {
                ContentUnavailableView("Nothing in the sky just now", systemImage: "sparkles")
            }
        }
    }
}

/// The day over its month in plain type, set on the paper with no box (as on Android).
private struct DateBlock: View {
    let date: Date

    var body: some View {
        VStack(spacing: 0) {
            Text(date.formatted(.dateTime.day()))
                .textStyle(.heroHeadline.size(24, lineHeight: 26))
                .foregroundStyle(.ink)
            Text(date.formatted(.dateTime.month(.abbreviated)).uppercased())
                .textStyle(.eyebrow)
                .foregroundStyle(.inkMuted)
        }
        .frame(width: 44)
        .accessibilityHidden(true)
    }
}

/// One sky event: what is happening, what astrology makes of it, and a question to ask about it
/// (Android: CelestialEventDetailSheet).
struct EventPage: View {
    @State private var chartModel = ChartPageModel.live()
    let event: CosmicEventsRepository.CelestialEvent
    let onAsk: (String) -> Void

    /// The body an event is about, when one picture tells it: a Full Moon, the Sun, a planet.
    private var pictured: String? {
        let id: String? = switch event.type {
        case .fullMoon, .supermoon: "moon"
        case .equinox: "sun"
        case .retrograde: RetrogradeGuide.shared.forEvent(event: event)?.planet.lowercased()
        default: nil
        }
        return hasSkyBody(id) ? id : nil
    }

    var body: some View {
        List {
            if let pictured {
                SkyBodyPicture(id: pictured, moonAngle: pictured == "moon" ? 180 : nil)
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    let eventDates = SkyDates.display(event)
                    let status = event.isUpcoming ? SkyDates.when(event) : "Past event"
                    let type = event.type.label.uppercased()
                    Text(status == eventDates ? type : "\(type) · \(status)")
                        .textStyle(.todayCaption.size(11).weight(.medium).tracking(1.2))
                        .foregroundStyle(.gold)
                    Text(event.title)
                        .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 32, lineHeight: 38, tracking: -0.3))
                        .foregroundStyle(.ink)
                    if !event.subtitle.isEmpty {
                        Text(event.subtitle).textStyle(.todayBody.size(15)).foregroundStyle(.inkSecondary)
                    }
                    Text(eventDates).textStyle(.todayCaption).foregroundStyle(.inkMuted)
                    if let time = SkyDates.preciseEventTime(event) {
                        let label = event.type == .equinox ? "Occurs at" : "Peak at"
                        Text("\(label) \(time.formatted(date: .omitted, time: .shortened))")
                            .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                    }
                }
                .padding(.vertical, 8)
            }
            // Paragraphs in the reading face, like every other reading (as on Android).
            Section("What's happening") {
                Text(event.description_).textStyle(.todayReading).foregroundStyle(.ink)
            }
            Section("In astrology") {
                Text(event.impact).textStyle(.todayReading).foregroundStyle(.ink)
            }
            Section("Live Activity") { SkyLiveControl(target: event.id) }
            if let guide = RetrogradeGuide.shared.forEvent(event: event) {
                Section("What \(guide.planet) looks after") {
                    Text(guide.rules).textStyle(.todayReading).foregroundStyle(.ink)
                }
                if let profile = ProfileStore.shared.profile {
                    let chart = chartModel.current(for: profile).map(CastChart.init)
                    let sun = chart?.sun ?? ((1...12).contains(profile.birthMonth) && (1...31).contains(profile.birthDay)
                        ? SunSign.name(profile: profile) : nil)
                    if let personal = RetrogradeGuide.shared.forYou(guide: guide, event: event, sun: sun, rising: chart?.rising) {
                        Section("For you") { Text(personal).textStyle(.todayReading).foregroundStyle(.ink) }
                    }
                }
                Section("Good for") {
                    ForEach(guide.goodFor, id: \.self) { Text($0).textStyle(.todayBody).foregroundStyle(.ink) }
                }
                Section("Wait on, if it can wait") {
                    ForEach(guide.waitOn, id: \.self) { Text($0).textStyle(.todayBody).foregroundStyle(.ink) }
                }
                Section("In real life") {
                    ForEach(guide.inLife, id: \.self) { Text($0).textStyle(.todayBody).foregroundStyle(.ink) }
                }
                Section("The rhythm") { Text(guide.rhythm).textStyle(.todayReading).foregroundStyle(.ink) }
                Section {
                    NavigationLink("Understanding retrogrades", value: ExploreRoute.read(Readables.shared.RETROGRADE))
                    if let id = Readables.shared.planetId(planet: guide.planet) {
                        NavigationLink("The story of \(guide.planet)", value: ExploreRoute.read(id))
                    }
                }
            }
            Section {
                Button("Ask how it affects you") {
                    onAsk("\(event.title) (\(SkyDates.display(event))). How might this event relate to my birth chart, and what should I keep in mind?")
                }
                .textStyle(.todayBody.weight(.semibold))
            }
        }
        .listStyle(.insetGrouped)
        .orbitaraList()
        .navigationTitle(event.type.label)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: ProfileStore.shared.profile.map { ChartProfileKey(profile: $0) }) {
            if let profile = ProfileStore.shared.profile { await chartModel.load(profile) }
            else { chartModel.cancel() }
        }
    }
}

// MARK: - Long reads

/// One long read: its eyebrow, title and old line, the sections, then three or four pages to
/// read next, each pushed on top so a reader can follow one into the next (Android: ReadablePage).
struct ReadablePage: View {
    let id: String
    @Binding var path: [ExploreRoute]
    var lead: String? = nil
    var onAsk: ((String) -> Void)? = nil
    var onRead: ((String) -> Void)? = nil
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var library = LibraryProgressStore.shared
    @State private var readingOwner = AuthService.shared.accountKey
    @State private var published = PublishedLibraryStore.shared

    var body: some View {
        let _ = published.revision
        if let page = Readables.shared.get(id: id) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // A planet's story opens on the planet itself; everything else on its engraving.
                    let storyBody = page.id.replacingOccurrences(of: "planet_", with: "")
                    if page.kind == .planet, hasSkyBody(storyBody) {
                        SkyBodyPicture(id: storyBody).padding(.bottom, 12)
                    } else if let plate = page.plate, FeatureEngraving.image(plate, dark: true) != nil {
                        FeatureEngraving(name: plate)
                            .frame(height: 160)
                            .frame(maxWidth: .infinity)
                            .padding(.bottom, 20)
                    }
                    Eyebrow(page.eyebrow)
                    Text(page.title)
                        .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 36, lineHeight: 41, tracking: -0.4))
                        .foregroundStyle(.ink)
                        .padding(.top, 8)
                        .accessibilityAddTraits(.isHeader)
                    Text("\(page.kind.label) · \(page.minutes) min")
                        .textStyle(.todayCaption)
                        .foregroundStyle(.inkMuted)
                        .padding(.top, 6)
                    if let lead, !lead.isEmpty {
                        Text(lead).textStyle(.todayReading).foregroundStyle(.ink)
                            .padding(.top, 24)
                    }
                    if let quote = page.quote {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("“\(quote.text)”").textStyle(.ritual.size(20, lineHeight: 28)).foregroundStyle(.ink)
                            Text(quote.source).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                        }
                        .padding(.leading, 14)
                        .overlay(alignment: .leading) { Rectangle().fill(Color.gold).frame(width: 1.5) }
                        .padding(.top, 26)
                    }
                    ForEach(Array(page.sections.enumerated()), id: \.offset) { _, section in
                        VStack(alignment: .leading, spacing: 10) {
                            if let heading = section.heading {
                                Text(heading).textStyle(.editorialTitle.size(22, lineHeight: 28)).foregroundStyle(.ink)
                                    .accessibilityAddTraits(.isHeader)
                            }
                            Text(section.body).textStyle(.todayReading).foregroundStyle(.ink)
                        }
                        .padding(.top, 28)
                    }
                    if library.loadFailed || library.writeFailed {
                        Text(library.loadFailed ? "Your saved library couldn't be opened. Your local copy is kept." : "We couldn't save that change. Please try again.")
                            .textStyle(.todayCaption).foregroundStyle(.inkSecondary).padding(.top, 24)
                        Button("Retry saved library") { library.reload() }.frame(minHeight: 44).tint(.gold)
                    }
                    Button {
                        library.toggleCompleted(page.id, owner: readingOwner)
                    } label: {
                        Label(library.value.completed.contains(page.id) ? "Read · mark unread" : "Mark as read",
                            systemImage: library.value.completed.contains(page.id) ? "checkmark.circle.fill" : "checkmark.circle")
                            .textStyle(.todayBody).frame(minHeight: 48)
                    }.tint(.gold).padding(.top, 24).disabled(readingOwner != AuthService.shared.accountKey)
                    if !page.reflectionPrompt.isEmpty {
                        Text(page.reflectionPrompt).textStyle(.ritual.size(22, lineHeight: 30))
                            .foregroundStyle(.ink).padding(.top, 30)
                    }
                    if page.kind == .planet || page.kind == .house {
                        PrimaryPill("See how this affects you") {
                            let question = "How does \(page.shortName) in my birth chart affect my everyday life? Give me a fuller reading and something useful to reflect on."
                            if let onAsk { onAsk(question) } else { router.ask(question) }
                        }.padding(.top, 18)
                    }
                    if !page.sources.isEmpty {
                        Eyebrow("Sources", color: .inkMuted).padding(.top, 32)
                        Text("These sources support the sky facts and historical context.")
                            .textStyle(.todayCaption).foregroundStyle(.inkMuted).padding(.top, 6)
                        ForEach(Array(page.sources.enumerated()), id: \.offset) { _, source in
                            if let url = RemoteConfigSnapshot.webURL(source.url) {
                                Link(destination: url) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(source.title).textStyle(.todayCaption.weight(.medium)).foregroundStyle(.gold)
                                        Text(source.scope).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                                    }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                }.padding(.top, 10)
                            }
                        }
                    }
                    let related = page.related.compactMap { Readables.shared.get(id: $0) }
                    if !related.isEmpty {
                        Eyebrow("Keep reading", color: .inkMuted)
                            .padding(.top, 40)
                        VStack(spacing: 0) {
                            ForEach(related, id: \.id) { next in
                                Button {
                                    if let onRead { onRead(next.id) } else { path.append(.read(next.id)) }
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(next.title).textStyle(.editorialTitle.size(20, lineHeight: 25)).foregroundStyle(.ink)
                                            Text("The story of \(next.shortName) · \(next.minutes) min").textStyle(.todayCaption).foregroundStyle(.inkMuted)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(.inkMuted)
                                    }
                                    .padding(.vertical, 14)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                Hairline()
                            }
                        }
                        .padding(.top, 8)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(page.shortName.prefix(1).uppercased() + page.shortName.dropFirst())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        library.toggleSaved(page.id, owner: readingOwner)
                    } label: {
                        Image(systemName: library.value.saved.contains(page.id) ? "bookmark.fill" : "bookmark")
                    }
                    .accessibilityLabel(library.value.saved.contains(page.id) ? "Remove saved read" : "Save for later")
                    .disabled(readingOwner != AuthService.shared.accountKey)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: "\(page.title)\n\n\(page.sections.first?.body ?? "")\n\nFrom Orbitara") {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
            .task(id: id) {
                library.activate()
                if let day = LibraryReadingBridge.day { library.open(id, day: day, owner: readingOwner) }
            }
            .onChange(of: AuthService.shared.accountKey) { dismiss() }
        } else {
            ContentUnavailableView("This read isn't available", systemImage: "book.closed")
        }
    }
}
