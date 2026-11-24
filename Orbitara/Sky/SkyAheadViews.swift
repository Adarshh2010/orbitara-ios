import OrbitaraCore
import SwiftUI

/// The reader's sidereal rising sign, 0–11, or -1 when the birth time, place or zone is missing
/// (Android: SkyAheadScreens.risingSignOf). The same chart Ask casts, so the houses named here
/// are the houses Ask names.
enum ReaderRising {
    static func sign(for profile: UserProfile) -> Int {
        guard let time = BirthClock.shared.normalize(raw: profile.birthTime),
              let year = Int32(profile.birthYear),
              let month = Int32(exactly: profile.birthMonth), let day = Int32(exactly: profile.birthDay),
              let zone = profile.timeZoneId, TimeZone(identifier: zone) != nil,
              let lat = profile.latitude, let lon = profile.longitude,
              let chart = Sky.shared.castNatal(year: year, month: month, day: day, time24: time,
                                               zoneId: zone, latitude: lat, longitude: lon),
              let ascendant = chart.getPlanet(name: "Ascendant")?.longitude
        else { return -1 }
        return Int(SkyAheadBridge.shared.signOf(siderealLongitude: ascendant))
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
            Text(SkyAheadDates.label(item).uppercased())
                .textStyle(.eyebrow).foregroundStyle(.gold)
            Text(item.title).textStyle(.editorialTitle).foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(item.body).textStyle(.todayBody).foregroundStyle(.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let onAsk {
                Button("Ask about this") { onAsk("What will \(item.title.lowercased()) mean for me?") }
                    .textStyle(.todayCaption.weight(.semibold))
                    .foregroundStyle(.ink)
                    .underline()
                    .padding(.top, 4)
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
                Eyebrow("Your sky ahead")
                Text("What’s coming\nfor you").textStyle(.heroHeadline).foregroundStyle(.ink).padding(.top, 10)
                Text("The planets that matter most, moving through your chart. Each one changes a part of your life for weeks, months or years.")
                    .textStyle(.todayBody).foregroundStyle(.inkSecondary).padding(.top, 12)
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
                PageEnd(line: "Dates from the planets’ real positions, in your whole-sign houses.").padding(.top, 48)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
        }
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle("Your sky ahead")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPro) { PaywallView(reason: .general) }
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
/// Free readers see the headline, the first line and the practice (Android: YourWeekScreen).
struct YourWeekPage: View {
    let profile: UserProfile
    var onPractice: (String) -> Void
    var onWrite: (String) -> Void

    @State private var week: SkyAhead.Week?
    @State private var rising = -1
    @State private var showPro = false
    @State private var session = ProfileStore.shared.lease

    private var isPro: Bool { AccountPresentation.shared.isPremium }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Eyebrow("Your week")
                if let week {
                    Text(week.headline).textStyle(.heroHeadline).foregroundStyle(.ink).padding(.top, 10)
                        .fixedSize(horizontal: false, vertical: true)
                    if rising < 0 { BirthTimeNote().padding(.top, 18) }
                    let lines = isPro ? week.lines : Array(week.lines.prefix(1))
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            Hairline()
                            Text(line).textStyle(.todayReading).foregroundStyle(.ink)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.vertical, 16)
                        }
                    }
                    .padding(.top, 20)

                    Hairline()
                    Eyebrow("This week’s practice").padding(.top, 22)
                    Text(week.practice).textStyle(.todayBody).foregroundStyle(.ink).padding(.top, 8)
                    PrimaryPill("Begin") { onPractice(week.practicePage) }.padding(.top, 14)

                    if isPro {
                        Eyebrow("A question to write about").padding(.top, 30)
                        Text(week.prompt).textStyle(.ritual).foregroundStyle(.ink).padding(.top, 8)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Write about it") { onWrite(week.prompt) }
                            .textStyle(.todayBody.weight(.semibold)).foregroundStyle(.ink).underline()
                            .padding(.top, 12)
                    } else {
                        ProContinuation(title: "The rest of your week",
                                        line: "Every change in your chart this week, and a question to write about in your journal.",
                                        onUnlock: { showPro = true })
                            .padding(.top, 30)
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                }
                PageEnd(line: "A new week every Sunday.").padding(.top, 48)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
        }
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle("Your week")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPro) { PaywallView(reason: .general) }
        .task(id: session) {
            let sign = ReaderRising.sign(for: profile)
            let zone = TimeZone.current.identifier
            let ms = Int64(Date().timeIntervalSince1970 * 1000)
            let result = await Task.detached { SkyAheadBridge.shared.week(risingSign: Int32(sign), epochMs: ms, zoneId: zone) }.value
            rising = sign
            week = result
        }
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
                    Eyebrow(SkyAheadDates.label(item))
                    Text(item.title).textStyle(.heroHeadline).foregroundStyle(.ink).padding(.top, 10)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(item.body).textStyle(.todayReading).foregroundStyle(.ink).padding(.top, 14)
                        .fixedSize(horizontal: false, vertical: true)
                    if SkyAheadBridge.shared.house(item: item) == 0 { BirthTimeNote().padding(.top, 18) }

                    Eyebrow("The ritual").padding(.top, 30)
                    let steps = isPro ? ritual.steps : Array(ritual.steps.prefix(1))
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                            Hairline()
                            HStack(alignment: .firstTextBaseline, spacing: 14) {
                                Text("\(index + 1)").textStyle(.ritual).foregroundStyle(.gold)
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
                        .textStyle(.todayBody.weight(.semibold)).foregroundStyle(.ink).underline()
                        .padding(.top, 14)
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
                PageEnd(line: "A New Moon and a Full Moon every month.").padding(.top, 48)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
        }
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle("Moon ritual")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPro) { PaywallView(reason: .general) }
        .task(id: session) {
            let sign = ReaderRising.sign(for: profile)
            let zone = TimeZone.current.identifier
            let ms = Int64(Date().timeIntervalSince1970 * 1000)
            ritual = await Task.detached { SkyAheadBridge.shared.nextRitual(risingSign: Int32(sign), epochMs: ms, zoneId: zone) }.value
            loaded = true
        }
    }
}
