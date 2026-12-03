import Combine
import OrbitaraCore
import SwiftUI
import UIKit

/// The reader's sidereal rising sign, 0–11, or -1 when the birth time, place or zone is missing
/// (Android: SkyAheadScreens.risingSignOf). The same chart Ask casts, so the houses named here
/// are the houses Ask names.
enum ReaderRising {
    static func sign(for profile: UserProfile) -> Int {
        guard let ascendant = chart(for: profile)?.getPlanet(name: "Ascendant")?.longitude else { return -1 }
        return Int(SkyAheadBridge.shared.signOf(siderealLongitude: ascendant))
    }

    /// The Moon's star at birth; nil without a real birth time and place.
    static func birthStar(for profile: UserProfile?) -> BirthStars.Star? {
        profile.flatMap { YourSkyBridge.shared.birthStar(chart: chart(for: $0)) }
    }

    private static func chart(for profile: UserProfile) -> NatalChartData? {
        guard let time = BirthClock.shared.normalize(raw: profile.birthTime),
              let year = Int32(profile.birthYear),
              let month = Int32(exactly: profile.birthMonth), let day = Int32(exactly: profile.birthDay),
              let zone = profile.timeZoneId, TimeZone(identifier: zone) != nil,
              let lat = profile.latitude, let lon = profile.longitude,
              let chart = Sky.shared.castNatal(year: year, month: month, day: day, time24: time,
                                               zoneId: zone, latitude: lat, longitude: lon)
        else { return nil }
        return chart
    }
}

private enum SkyAheadDates {
    private static let parser: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func date(_ item: SkyAhead.Item) -> Date? { parser.date(from: SkyAheadBridge.shared.isoDate(item: item)) }

    static func label(_ item: SkyAhead.Item) -> String {
        guard let d = date(item) else { return "" }
        return d.formatted(.dateTime.day().month(.abbreviated).year())
    }

    static func month(_ item: SkyAhead.Item) -> String {
        guard let d = date(item) else { return "" }
        return d.formatted(.dateTime.month(.wide).year())
    }
}

/// Three ways into the reader's own sky, under the Big Three on Explore.
struct YourSkySection: View {
    @Binding var path: [ExploreRoute]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Your sky")
            VStack(spacing: 0) {
                row("Your week", "What the next seven days bring, one practice and one question", .yourWeek)
                Hairline()
                row("Your sky ahead", "The next two years of planets moving through your chart", .skyAhead)
                Hairline()
                row("Moon ritual", "The next New or Full Moon in your chart, and what to do with it", .moonRitual)
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
        }
    }

    private func row(_ title: String, _ line: String, _ route: ExploreRoute) -> some View {
        Button { path.append(route) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).textStyle(.editorialTitle).foregroundStyle(.ink)
                    Text(line).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.inkMuted).accessibilityHidden(true)
            }
            .padding(.vertical, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// One dated change in the reader's chart.
private struct SkyAheadRow: View {
    let item: SkyAhead.Item
    var onAsk: ((String) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(SkyAheadDates.label(item).uppercased())
                        .textStyle(.eyebrow).foregroundStyle(.gold)
                    Text(item.title).textStyle(.editorialTitle).foregroundStyle(.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !SkyAheadBridge.shared.isNewMoon(item: item), hasSkyBody(item.planet.lowercased()) {
                    SkyThumb(id: item.planet.lowercased(), size: 40, moonAngle: item.kind == .fullMoon ? 180 : nil).padding(.trailing, 8)
                }
            }
            Text(item.body).textStyle(.todayBody).foregroundStyle(.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let onAsk {
                Button("Ask about this") { onAsk("What will \(item.title.lowercased()) mean for me?") }
                    .textStyle(.todayCaption.size(15))
                    .foregroundStyle(.gold)
                    .frame(minHeight: 44)
            }
        }
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }
}

/// A locked continuation: what is behind Pro, and the one way in.
private struct ProContinuation: View {
    let title: String
    let line: String
    let onUnlock: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Hairline()
            Text(title).textStyle(.editorialTitle).foregroundStyle(.ink).padding(.top, 14)
            Text(line).textStyle(.todayBody).foregroundStyle(.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            PrimaryPill("Open with Pro", action: onUnlock).padding(.top, 6)
        }
    }
}

private struct BirthTimeNote: View {
    var body: some View {
        Text("Add your birth time and place in Profile, and each date will name the part of your life it touches.")
            .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.hairline, lineWidth: 0.8))
    }
}

/// "Your sky ahead" (Pro): Jupiter and Saturn over two years, Mars and Venus over twelve months.
/// Free readers see the first two dates (Android: SkyAheadScreen).
struct SkyAheadPage: View {
    let profile: UserProfile
    var onAsk: (String) -> Void

    @State private var items: [SkyAhead.Item] = []
    @State private var rising = -1
    @State private var showPro = false
    @State private var session = ProfileStore.shared.lease

    private var isPro: Bool { AccountPresentation.shared.isPremium }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SkyPhoto(name: "cliffs", bleed: 20).padding(.bottom, 26)
                Eyebrow("Your sky ahead")
                Text("What’s coming\nfor you").textStyle(.heroHeadline).foregroundStyle(.ink).padding(.top, 10)
                if rising < 0 { BirthTimeNote().padding(.top, 18) }
                let shown = isPro ? items : Array(items.prefix(2))
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.offset) { index, item in
                        if index == 0 || SkyAheadDates.month(item) != SkyAheadDates.month(shown[index - 1]) {
                            Text(SkyAheadDates.month(item)).textStyle(.ritual).foregroundStyle(.ink).padding(.top, 26)
                        }
                        Hairline()
                        SkyAheadRow(item: item, onAsk: onAsk)
                    }
                }
                .padding(.top, 8)
                if !isPro && items.count > 2 {
                    ProContinuation(title: "\(items.count - 2) more dates ahead",
                                    line: "See every change in your chart for the next two years, and ask about any of them.",
                                    onUnlock: { showPro = true })
                        .padding(.top, 8)
                }
                PageEnd().padding(.top, 48)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
        }
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle("Your sky ahead")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPro) { PaywallView(reason: .skyAhead) }
        .task(id: session) { await load() }
    }

    private func load() async {
        let sign = ReaderRising.sign(for: profile)
        let zone = TimeZone.current.identifier
        let ms = Int64(Date().timeIntervalSince1970 * 1000)
        let list = await Task.detached { SkyAheadBridge.shared.ahead(risingSign: Int32(sign), epochMs: ms, zoneId: zone) }.value
        rising = sign
        items = list
    }
}

/// "Your week": the next seven days, the biggest change first, one practice and one question.
/// Free readers see the lead transit, their first Moon period and the practice.
struct YourWeekPage: View {
    let profile: UserProfile
    var onPractice: (String) -> Void
    var onWrite: (String) -> Void
    var onAsk: (String) -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var plan = WeeklyMoonPlan(now: .now, zone: .current)
    @State private var reading: Reading?
    @State private var showPro = false
    @State private var session = ProfileStore.shared.lease

    private var isPro: Bool { AccountPresentation.shared.isPremium }
    private var canAsk: Bool { AuthService.shared.isSignedIn && ProfileStore.shared.isCurrent(session) }

    private struct Reading {
        let plan: WeeklyMoonPlan
        let week: SkyAhead.Week
        let rising: Int
        let days: [WeeklyMoonPlan.Day]

        var journalPrompt: String {
            guard week.items.isEmpty else { return week.prompt }
            if let house = days.last?.house { return SkyAhead.shared.HOUSE_PROMPTS[house - 1] }
            return "What would I like to make time for over the next seven days?"
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SkyPhoto(name: "earthset", bleed: 20).padding(.bottom, 26)
                Eyebrow("Your week")
                if let reading, reading.plan == plan {
                    weekContent(reading)
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
        }
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle("Your week")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPro) { PaywallView(reason: .week) }
        .onChange(of: scenePhase) { _, phase in refreshPlanIfActive(phase) }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)
            .merge(with: NotificationCenter.default.publisher(for: .NSCalendarDayChanged))) { _ in refreshPlan() }
        .task(id: plan) {
            let requested = plan
            let sign = ReaderRising.sign(for: profile)
            let result = await Task.detached {
                let start = Int64(requested.start.timeIntervalSince1970 * 1000)
                let week = SkyAheadBridge.shared.week(risingSign: Int32(sign), epochMs: start, zoneId: requested.zone.identifier)
                let days = requested.days(rising: sign, signAt: siderealMoonSign)
                return (week, days)
            }.value
            guard !Task.isCancelled, requested == plan, ProfileStore.shared.isCurrent(session) else { return }
            reading = Reading(plan: requested, week: result.0, rising: sign, days: result.1)
        }
    }

    @ViewBuilder private func weekContent(_ reading: Reading) -> some View {
        let week = reading.week
        let headline = week.items.isEmpty && !reading.days.isEmpty ? "The Moon through your week" : week.headline
        Text(headline).textStyle(.heroHeadline).foregroundStyle(.ink).padding(.top, 10)
            .fixedSize(horizontal: false, vertical: true)
        if reading.rising < 0 { BirthTimeNote().padding(.top, 18) }
        let lead = week.items.firstIndex { $0.title == week.headline } ?? 0
        let lines = isPro ? week.lines : Array(week.lines.dropFirst(lead).prefix(1))
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Hairline()
                Text(line).textStyle(.todayReading).foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 16)
            }
        }
        .padding(.top, 20)

        if !reading.days.isEmpty {
            WeekDaysView(days: reading.days, events: week.items, plan: plan, profile: profile, isPro: isPro, canAsk: canAsk,
                         onAsk: { onAsk($0) }, onPro: { showPro = true })
        }
        if canAsk {
            Button("Ask about this week") {
                guard canAsk else { return }
                onAsk(plan.weekQuestion(lead: week.items.isEmpty ? nil : week.headline))
            }
            .textStyle(.todayCaption.weight(.semibold)).tint(.gold)
            .frame(minHeight: 44)
        }

        Hairline().padding(.top, 24)
        Eyebrow("This week’s practice").padding(.top, 22)
        Text(week.practice).textStyle(.todayBody).foregroundStyle(.ink).padding(.top, 8)
        PrimaryPill("Begin") { onPractice(week.practicePage) }.padding(.top, 14)

        if isPro {
            Eyebrow("A question to write about").padding(.top, 30)
            Text(reading.journalPrompt).textStyle(.ritual).foregroundStyle(.ink).padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
            Button("Write about it") { onWrite(reading.journalPrompt) }
                .textStyle(.todayCaption.size(15)).foregroundStyle(.gold).frame(minHeight: 44)
        } else {
            ProContinuation(title: "The rest of your week",
                            line: "See every day in detail, ask about the dates that matter to you, and get a journal prompt for your week.",
                            onUnlock: { showPro = true })
                .padding(.top, 30)
        }
        YearAheadInvite()
    }

    private func refreshPlan() {
        plan = WeeklyMoonPlan(now: .now, zone: .current)
    }

    private func refreshPlanIfActive(_ phase: ScenePhase) {
        if phase == .active { refreshPlan() }
    }
}

/// The next New or Full Moon in the reader's chart and three steps (Pro past the first).
/// Android: MoonRitualScreen.
struct MoonRitualPage: View {
    let profile: UserProfile
    var onPractice: (String) -> Void
    var onWrite: (String) -> Void

    @State private var ritual: SkyAhead.Ritual?
    @State private var loaded = false
    @State private var showPro = false
    @State private var session = ProfileStore.shared.lease

    private var isPro: Bool { AccountPresentation.shared.isPremium }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let ritual {
                    let item = ritual.item
                    // A New Moon is dark; what it looks like is the Sun's light around it.
                    if SkyAheadBridge.shared.isNewMoon(item: item) {
                        SkyPhoto(name: "eclipse", bleed: 20).padding(.bottom, 26)
                    } else {
                        SkyBodyPicture(id: "moon", moonAngle: 180).padding(.bottom, 12)
                    }
                    Eyebrow(SkyAheadDates.label(item))
                    Text(item.title).textStyle(.heroHeadline).foregroundStyle(.ink).padding(.top, 10)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(item.body).textStyle(.todayReading).foregroundStyle(.ink).padding(.top, 14)
                        .fixedSize(horizontal: false, vertical: true)
                    if let day = MoonHouses.shared.day(house: SkyAheadBridge.shared.house(item: item)) {
                        Text("How it may feel").textStyle(.todayCaption).foregroundStyle(.gold).padding(.top, 18)
                        Text("\(day.feels) \(day.shows)").textStyle(.todayReading).foregroundStyle(.ink).padding(.top, 6)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if SkyAheadBridge.shared.house(item: item) == 0 { BirthTimeNote().padding(.top, 18) }

                    Eyebrow("The ritual").padding(.top, 30)
                    let steps = isPro ? ritual.steps : Array(ritual.steps.prefix(1))
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                            Hairline()
                            HStack(alignment: .firstTextBaseline, spacing: 14) {
                                if isPro { Text("\(index + 1)").textStyle(.ritual).foregroundStyle(.gold) }
                                Text(step).textStyle(.todayBody).foregroundStyle(.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.vertical, 14)
                        }
                    }
                    .padding(.top, 10)
                    PrimaryPill(SkyAheadBridge.shared.isNewMoon(item: item) ? "Begin the meditation" : "Play a calm sound") {
                        onPractice(ritual.practicePage)
                    }
                    .padding(.top, 16)
                    if isPro {
                        Button(SkyAheadBridge.shared.isNewMoon(item: item) ? "Write your intention" : "Write what you’re letting go") {
                            onWrite(item.prompt)
                        }
                        .textStyle(.todayCaption.size(15)).foregroundStyle(.gold).frame(minHeight: 44)
                    } else {
                        ProContinuation(title: "The full ritual",
                                        line: "All three steps for every New and Full Moon, written for your chart.",
                                        onUnlock: { showPro = true })
                            .padding(.top, 30)
                    }
                } else if loaded {
                    Text("The next Moon could not be found. Please try again later.")
                        .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                }
                PageEnd().padding(.top, 48)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
        }
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle("Moon ritual")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPro) { PaywallView(reason: .moonRitual) }
        .task(id: session) {
            let sign = ReaderRising.sign(for: profile)
            let zone = TimeZone.current.identifier
            let ms = Int64(Date().timeIntervalSince1970 * 1000)
            ritual = await Task.detached { SkyAheadBridge.shared.nextRitual(risingSign: Int32(sign), epochMs: ms, zoneId: zone) }.value
            loaded = true
        }
    }
}

/// The close of Your week: the year ahead, as the report it is (bought once), as on Android.
struct YearAheadInvite: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        let owned = AccountPresentation.shared.forecast2027Unlocked
        if RemoteConfigStore.shared.isEnabled("forecast2027") || owned {
            VStack(alignment: .leading, spacing: 8) {
                Hairline()
                Eyebrow("The year ahead").padding(.top, 14)
                Text("Your 2027, month by month").textStyle(.editorialTitle).foregroundStyle(.ink)
                Text("Know which months to push, which to rest, and the dates that matter most to your own chart. Love, work and money, in a book you keep.")
                    .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(owned ? "Open your 2027" : "See your 2027") { router.open(.year2027) }
                    .textStyle(.todayBody.weight(.semibold)).tint(.gold)
                    .frame(minHeight: 44)
            }
            .padding(.top, 40)
        }
    }
}

/// The Moon's Vedic sign, 0 to 11.
nonisolated func siderealMoonSign(_ date: Date) -> Int? {
    let engine = PlanetaryTransitEngine.shared
    let jd = engine.julianDay(epochMs: Int64(date.timeIntervalSince1970 * 1000))
    guard let longitude = engine.tropicalLongitudeOf(name: "Moon", jd: jd)?.doubleValue, longitude.isFinite else { return nil }
    return Int(SkyAheadBridge.shared.signOf(siderealLongitude: longitude - engine.ayanamsaAt(jd: jd)))
}

/// The week as seven days in a row and the chosen day in full: the Moon's sign and the part of
/// the reader's life it lights, how the day tends to feel, what it is good for and what to go easy
/// on (shared MoonHouses, or the Moon's sign without a birth time). Free readers see today in full; the other days are Pro. Android: WeekDays.
struct WeekDaysView: View {
    let days: [WeeklyMoonPlan.Day]
    let events: [SkyAhead.Item]
    let plan: WeeklyMoonPlan
    let profile: UserProfile
    let isPro: Bool
    let canAsk: Bool
    var onAsk: (String) -> Void
    var onPro: () -> Void
    @State private var selected = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Each day's Moon, degrees past new, only ever growing so the light never runs backwards.
    private var angles: [Double] {
        days.reduce(into: []) { out, day in
            var a = Sky.shared.moon(latitude: 0, longitude: 0, zoneId: plan.zone.identifier,
                epochMs: Int64(day.date.timeIntervalSince1970 * 1000), placeLabel: "").elongationDeg
            while let last = out.last, a < last { a += 360 }
            out.append(a)
        }
    }

    private func format(_ date: Date, _ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.timeZone = plan.zone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }

    var body: some View {
        let index = min(selected, days.count - 1)
        let angles = angles
        let day = days[index]
        let open = isPro || index == 0
        let sign = SkyAhead.shared.SIGNS[day.sign]
        let houseName = day.house.map { SkyAhead.shared.ordinal(n: Int32($0)) }
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow("Day by day").padding(.top, 12)
            HStack(spacing: 6) {
                ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                    let chosen = i == index
                    let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
                    Button { selected = i } label: {
                        VStack(spacing: 2) {
                            Text(format(d.date, "EEE")).textStyle(.todayCaption.size(12)).foregroundStyle(chosen ? Color.gold : Color.inkMuted)
                            Text(format(d.date, "d")).textStyle(.editorialTitle.size(21, lineHeight: 26))
                                .foregroundStyle(isPro || i == 0 ? Color.ink : Color.inkMuted)
                            // That day's own Moon; the sign is spelled out below.
                            MoonFilm(elongation: angles[i], size: 20).padding(.top, 4)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(chosen ? Color.ink.opacity(0.06) : Color.clear, in: shape)
                        .overlay(shape.strokeBorder(chosen ? Color.gold : Color.hairline, lineWidth: 1))
                        .contentShape(shape)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(format(d.date, "EEEE d MMMM") + (isPro || i == 0 ? "" : ", part of Pro"))
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
            .padding(.top, 12)

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Eyebrow(index == 0 ? "Today" : format(day.date, "EEEE d MMMM"))
                    Text("Moon in \(sign)").textStyle(.editorialTitle).foregroundStyle(.ink)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // Choosing a day moves the light across the Moon from the last day to this one.
                MoonFilm(elongation: angles[index], size: 60)
                    .animation(reduceMotion ? nil : .timingCurve(0.4, 0, 0.2, 1, duration: 1.1), value: index)
            }
            .padding(.top, 18)
            if open {
                detail(day)
                if canAsk {
                    Button("Ask about this day") { onAsk(plan.dayQuestion(day, signName: sign, houseName: houseName)) }
                        .textStyle(.todayBody.weight(.semibold)).tint(.gold).frame(minHeight: 44)
                }
            } else {
                detail(day)
                    .blur(radius: 7)
                    .accessibilityHidden(true)
                Button("See every day with Pro", action: onPro)
                    .textStyle(.todayBody.weight(.semibold)).tint(.gold).frame(minHeight: 44)
                    .accessibilityHint("The detail for this day is part of Pro")
            }
        }
        .padding(.bottom, 8)
    }

    private func detail(_ day: WeeklyMoonPlan.Day) -> some View {
        let sky = Sky.shared.moon(latitude: profile.latitude ?? 0, longitude: profile.longitude ?? 0,
                                  zoneId: plan.zone.identifier, epochMs: Int64(day.date.timeIntervalSince1970 * 1000), placeLabel: "")
        let key = format(day.date, "yyyy-MM-dd")
        let happening = events.filter { $0.on.description() == key }
        let moons = SkyAhead.shared.MOON_DAYS
        let moon = day.sign >= 0 && day.sign < moons.count ? moons[day.sign] : nil
        let house = day.house.flatMap { MoonHouses.shared.day(house: Int32($0)) }
        let place = day.house.map { "The Moon is in your \(SkyAhead.shared.ordinal(n: Int32($0))) house: \(SkyAhead.shared.HOUSE_THEMES[$0 - 1])." }
        return VStack(alignment: .leading, spacing: 10) {
            // One voice a day: the house when it is known, the Moon's sign only when it is not.
            if let house {
                Text(house.feels).textStyle(.ritual).foregroundStyle(.ink)
                Text(house.shows).textStyle(.todayReading).foregroundStyle(.ink)
            } else if let moon {
                Text("The mood is \(moon.mood).").textStyle(.todayReading).foregroundStyle(.ink)
            }
            VStack(alignment: .leading, spacing: 10) {
                if let good = house?.goodFor ?? moon?.goodFor { line("Good for", good) }
                if let easy = house?.goEasyOn ?? moon?.goEasyOn { line("Go easy on", easy) }
                ForEach(Array(happening.enumerated()), id: \.offset) { _, item in line("Also", item.title) }
                if let later = plan.laterSign(day, signAt: siderealMoonSign) {
                    line("Later", "The Moon moves into \(SkyAhead.shared.SIGNS[later]), so tomorrow’s mood begins.")
                }
            }
            .padding(.top, 2)
            Text([place, "\(sky.phaseName), \(sky.illuminatedPercent)% lit."].compactMap { $0 }.joined(separator: " "))
                .textStyle(.todayCaption).foregroundStyle(.inkSecondary).padding(.top, 4)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 8)
    }

    /// A short label and what it says, the same on every day of the week.
    private func line(_ label: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(label).foregroundStyle(.gold).frame(width: 92, alignment: .leading)
            Text(text.prefix(1).uppercased() + text.dropFirst()).foregroundStyle(.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .textStyle(.todayBody)
    }
}
