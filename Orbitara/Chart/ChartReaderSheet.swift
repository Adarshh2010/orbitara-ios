import OrbitaraCore
import SwiftUI

/// Re-evaluate access from the current account on every presentation, never from a chart cache.
@MainActor enum ChartReadingAccessBridge {
    static var unlocked: Bool {
        ChartReadingAccess.shared.unlocked(isPro: AccountPresentation.shared.isPremium,
                                          natalUnlocked: AccountPresentation.shared.natalChartUnlocked)
    }
    static func planetOpen(_ name: String) -> Bool {
        ChartReadingAccess.shared.planetOpen(name: name, unlocked: unlocked)
    }
    static func houseOpen(_ number: Int) -> Bool {
        ChartReadingAccess.shared.houseOpen(house: Int32(clamping: number), unlocked: unlocked)
    }
}

struct ChartReaderSheet: View {
    let root: ChartReaderRoute
    let snapshot: ChartSnapshot
    let profile: UserProfile
    let onAsk: (String) -> Void
    var onIntroductionFinished: () -> Void = {}
    /// True when opened from the sidereal kundali: adds each house's Sanskrit name.
    var vedic = false
    @Environment(\.dismiss) private var dismiss
    @State private var path: [ChartReaderRoute] = []
    @State private var session = ProfileStore.shared.lease
    @State private var purchase: UnlockRoute?

    private enum UnlockRoute: String, Identifiable {
        case pro, natal
        var id: String { rawValue }
    }
    private var ownsSession: Bool { ProfileStore.shared.isCurrent(session) && ProfileStore.shared.profile == profile }

    var body: some View {
        NavigationStack(path: $path) {
            page(root)
                .navigationDestination(for: ChartReaderRoute.self) { page($0) }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .tint(.gold)
        .sheet(item: $purchase) { route in
            if ownsSession {
                switch route {
                case .pro: PaywallView(reason: .chart)
                case .natal: OneTimePurchaseView(product: .natalChart) { purchase = nil }
                }
            }
        }
        .onChange(of: ProfileStore.shared.lease) { purchase = nil; dismiss() }
        .onChange(of: ProfileStore.shared.profile) {
            if !ownsSession { purchase = nil; dismiss() }
        }
    }

    private func page(_ route: ChartReaderRoute) -> some View {
        content(route)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
    }

    @ViewBuilder private func content(_ route: ChartReaderRoute) -> some View {
        if ownsSession {
            switch route {
            case .intro(let start):
                ChartIntroductionView(pages: snapshot.introduction, note: snapshot.note, start: start,
                    canReadMore: snapshot.story != nil, birthMoon: BirthMoon(chart: CastChart(snapshot)), birthStar: ReaderRising.birthStar(for: ProfileStore.shared.profile), onDone: { onIntroductionFinished(); dismiss() }, onReadMore: { path.append(.story) })
            case .story:
                if let story = snapshot.story { ChartStoryView(story: story, onDone: { dismiss() }) }
            case .planet(let name):
                if let planet = snapshot.planets.first(where: { $0.name == name }) {
                    if ChartReadingAccessBridge.planetOpen(name) {
                        ChartPlanetView(planet: planet, house: snapshot.houses.first { $0.number == planet.house }, vedic: vedic, onAsk: ask)
                    } else {
                        lockedReading(.planet(planet))
                    }
                }
            case .house(let number):
                if let house = snapshot.houses.first(where: { $0.number == number }) {
                    if ChartReadingAccessBridge.houseOpen(number) {
                        ChartHouseView(house: house, planets: snapshot.planets.filter { $0.house == number }, vedic: vedic, onAsk: ask)
                    } else {
                        lockedReading(.house(house))
                    }
                }
            case .reading(let id, let lead):
                ReadablePage(id: id, path: .constant([]), lead: lead, onAsk: ask,
                             onRead: { if ownsSession { path.append(.reading($0, nil)) } })
            case .report:
                PersonalReportView(profile: profile, kind: .natal)
            case .studio(let mode):
                ChartStudioView(profile: profile, mode: mode)
            }
        } else {
            ContentUnavailableView("Reopen your birth chart", systemImage: "person.crop.circle",
                description: Text("Your profile changed. Return to your chart to see its current readings."))
        }
    }

    private func ask(_ question: String) {
        guard ownsSession else { return }
        onAsk(question + (vedic ? " Please use my Vedic sidereal chart with the Lahiri ayanamsa." : " Please use my Western tropical chart."))
    }

    private func lockedReading(_ subject: LockedChartSubject) -> some View {
        LockedChartReadingView(subject: subject, onPro: {
            guard ownsSession, !PurchaseService.shared.checkoutInProgress else { return }
            purchase = .pro
        }, onNatal: {
            guard ownsSession, !PurchaseService.shared.checkoutInProgress else { return }
            purchase = .natal
        })
    }
}

private enum LockedChartSubject {
    case planet(ChartSnapshot.Planet), house(ChartSnapshot.House)

    var eyebrow: String {
        switch self {
        case .planet: "Your placement"
        case .house: "Your house"
        }
    }

    var title: String {
        switch self {
        case .planet(let planet): "\(planet.name) in \(planet.sign)"
        case .house(let house): "House \(house.number) · \(house.overview.title)"
        }
    }
    var facts: String {
        switch self {
        case .planet(let planet):
            [planet.degree, planet.house.map { "House \($0)" }, planet.motion]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        case .house(let house):
            house.planets.isEmpty ? "No planets in this house" : house.planets.joined(separator: ", ")
        }
    }
    var benefits: [String] {
        switch self {
        case .planet(let planet):
            ["What \(planet.name) in \(planet.sign) means for you", "How it shows up in work, love and daily life",
             "Its strengths, what to watch, and one thing to try"]
        case .house:
            ["What this part of life looks like for you", "The planets working here and how they play out",
             "Strengths, what to watch, and one piece of advice"]
        }
    }
}

/// Native reader preview: visible chart facts, a specific promise and both existing purchases.
private struct LockedChartReadingView: View {
    let subject: LockedChartSubject
    let onPro: () -> Void
    let onNatal: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                // The planet itself, so the reader sees what the reading is about. A birth chart's
                // Moon is shown whole, because tonight's phase is not theirs.
                if case .planet(let planet) = subject, hasSkyBody(planet.name.lowercased()) {
                    SkyBodyPicture(id: planet.name.lowercased(), moonAngle: 180)
                }
                Eyebrow(subject.eyebrow)
                Text(subject.title).textStyle(.ritual.size(30, lineHeight: 36)).foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if !subject.facts.isEmpty {
                    Text(subject.facts).textStyle(.todayBody).foregroundStyle(.inkSecondary)
                }
                Text("Western (tropical)").textStyle(.todayCaption).foregroundStyle(.inkMuted)
                Hairline()
                Text("The full reading").textStyle(.ritual.size(24, lineHeight: 30)).foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
                ForEach(subject.benefits, id: \.self) { words in
                    Label {
                        Text(words).textStyle(.todayBody).foregroundStyle(.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "checkmark").foregroundStyle(.gold).accessibilityHidden(true)
                    }
                }
                Text("Sun, Moon, Mercury, Venus and the first \(Int(ChartReadingAccess.shared.FREE_HOUSES)) houses are always free.")
                    .textStyle(.todayCaption).foregroundStyle(.inkMuted)
                VStack(spacing: 12) {
                    PrimaryPill("Read with Pro", action: onPro)
                    Button("Or buy your birth chart once", action: onNatal)
                        .textStyle(.todayBody.weight(.medium)).foregroundStyle(.gold)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .buttonStyle(.plain)
                }
                .disabled(PurchaseService.shared.checkoutInProgress)
            }
            .padding(24).frame(maxWidth: 640, alignment: .leading).frame(maxWidth: .infinity)
        }
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle("Birth-chart reading").navigationBarTitleDisplayMode(.inline)
    }
}

struct ChartPlanetView: View {
    let planet: ChartSnapshot.Planet
    let house: ChartSnapshot.House?
    var vedic = false
    let onAsk: (String) -> Void

    /// Only the Moon's own star, and only from a chart with a real birth time.
    private var star: BirthStars.Star? {
        guard planet.name.caseInsensitiveCompare("Moon") == .orderedSame else { return nil }
        if let named = planet.nakshatra.flatMap({ BirthStars.shared.named(name: $0) }) { return named }
        return vedic && planet.house != nil && planet.degree != nil ? BirthStars.shared.at(siderealLongitude: planet.longitude) : nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 16) {
                    // A birth chart's Moon is not tonight's Moon, so it keeps its sign here.
                    if planet.name.lowercased() != "moon", hasSkyBody(planet.name.lowercased()) {
                        SkyThumb(id: planet.name.lowercased(), size: 52).padding(.horizontal, planet.name == "Saturn" ? 10 : 0)
                    } else {
                        Text(WesternSky.symbol(planet.name)).font(.system(size: 36)).foregroundStyle(.gold)
                            .frame(width: 52, height: 52).accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Eyebrow(planet.house.map { "House \($0)" } ?? "Placement")
                        Text(planet.name).textStyle(.ritual.size(30, lineHeight: 34)).foregroundStyle(.ink)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text([planet.sign, planet.degree, planet.motion].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .textStyle(.todayBody).foregroundStyle(.ink)
                    Text(vedic ? "Vedic (sidereal Lahiri)" : "Western (tropical)").textStyle(.todayCaption).foregroundStyle(.inkMuted)
                    // The Moon's star has its own reading below, so it is not named twice.
                    if let nakshatra = planet.nakshatra, star == nil {
                        Text("Nakshatra \(nakshatra)" + (planet.nakshatraLord.map { ", ruled by \($0)" } ?? ""))
                            .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                    }
                    if let dignity = planet.dignity { Text(dignity).textStyle(.todayCaption).foregroundStyle(.gold) }
                }
                if let star { BirthStarReading(star: star) }
                if planet.retrograde, let inward = BirthRetrogrades.shared.meaning(planet: planet.name) {
                    Hairline()
                    VStack(alignment: .leading, spacing: 8) {
                        Eyebrow("\(planet.name) was retrograde at your birth")
                        Text(inward).textStyle(.todayReading).foregroundStyle(.ink)
                    }
                }
                if let house {
                    Hairline()
                    VStack(alignment: .leading, spacing: 12) {
                        // The Sanskrit name belongs to the kundali; the Western page already says
                        // "House 3" at the top. Readings carry no doubt lines (as on Android).
                        if vedic { Eyebrow("House \(house.number) · \(house.overview.sanskrit)") }
                        Text(house.overview.title).textStyle(.ritual.size(22, lineHeight: 27)).foregroundStyle(.ink)
                        if let insight = planet.insight { ChartInsightLines(insight: insight) }
                        else { Text(house.overview.summary).textStyle(.todayReading).foregroundStyle(.ink) }
                    }
                    NavigationLink(value: ChartReaderRoute.house(house.number)) {
                        Label("House \(house.number)", systemImage: "circle.dotted").textStyle(.todayBody)
                    }.frame(minHeight: 44)
                }
                ChartReadableLink(id: planet.planetRead)
                ChartReadableLink(id: planet.houseRead)
                PrimaryPill("See how this affects you") { onAsk(planet.question) }
            }
            .padding(24).frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle(planet.name).navigationBarTitleDisplayMode(.inline)
    }
}

struct ChartHouseView: View {
    let house: ChartSnapshot.House
    let planets: [ChartSnapshot.Planet]
    var vedic = false
    let onAsk: (String) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Eyebrow(vedic ? "House \(house.number) · \(house.overview.sanskrit)" : "House \(house.number)")
                Text(house.overview.title).textStyle(.ritual.size(28, lineHeight: 33)).foregroundStyle(.ink)
                Text(planets.isEmpty ? "No planets in this house" : "In this house: \(house.planets.joined(separator: ", "))")
                    .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                Text(house.overview.summary).textStyle(.todayReading).foregroundStyle(.ink)
                Text(house.overview.themes.joined(separator: " · ")).textStyle(.todayCaption).foregroundStyle(.inkMuted)
                Hairline()
                ForEach(planets) { planet in
                    VStack(alignment: .leading, spacing: 10) {
                        NavigationLink(value: ChartReaderRoute.planet(planet.name)) {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(planet.sign.isEmpty ? planet.name : "\(planet.name) in \(planet.sign)")
                                        .textStyle(.ritual.size(22, lineHeight: 27)).foregroundStyle(.ink)
                                    Text([planet.degree, planet.nakshatra.map { "Nakshatra \($0)" }].compactMap { $0 }.joined(separator: " · "))
                                        .textStyle(.todayCaption).foregroundStyle(.inkMuted)
                                }
                                Spacer(minLength: 8)
                                Text("Details").textStyle(.todayCaption).foregroundStyle(.gold)
                            }.frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        if let insight = planet.insight { ChartInsightLines(insight: insight) }
                    }.padding(.vertical, 4)
                    Hairline()
                }
                if planets.isEmpty {
                    Text("No planets sit in your house \(house.number). That's normal: every chart has several empty houses. An empty house is read through the sign on it and that sign's ruling planet.")
                        .textStyle(.todayReading).foregroundStyle(.inkSecondary)
                }
                ChartReadableLink(id: house.readable)
                PrimaryPill("See how this affects you") { onAsk(house.question) }
            }.padding(24).frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle("House \(house.number)").navigationBarTitleDisplayMode(.inline)
    }
}

private struct ChartInsightLines: View {
    let insight: ChartSnapshot.Insight
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(insight.prediction).textStyle(.todayReading).foregroundStyle(.ink)
            line("Strengths", insight.strengths)
            line("Work and money", insight.work)
            line("Watch for", insight.caution)
            line("Advice", insight.advice)
        }
    }
    private func line(_ label: String, _ words: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).textStyle(.todayCaption).foregroundStyle(.inkMuted)
            Text(words).textStyle(.todayReading.size(16, lineHeight: 24)).foregroundStyle(.ink)
        }
    }
}

struct ChartReadableLink: View {
    let id: String?
    var body: some View {
        if let id, let page = Readables.shared.get(id: id) {
            NavigationLink(value: ChartReaderRoute.reading(id, nil)) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(page.title).textStyle(.ritual.size(20, lineHeight: 26)).foregroundStyle(.ink)
                        Text("\(page.kind.label) · \(page.minutes) min").textStyle(.todayCaption).foregroundStyle(.inkMuted)
                    }
                    Spacer(minLength: 12)
                    Image(systemName: "chevron.right").foregroundStyle(.gold)
                }.frame(minHeight: 48).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
    }
}
