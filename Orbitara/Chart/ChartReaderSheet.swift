import OrbitaraCore
import SwiftUI

struct ChartReaderSheet: View {
    let root: ChartReaderRoute
    let snapshot: ChartSnapshot
    let profile: UserProfile
    let onAsk: (String) -> Void
    var onIntroductionFinished: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var path: [ChartReaderRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            page(root)
                .navigationDestination(for: ChartReaderRoute.self) { page($0) }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .tint(.gold)
    }

    private func page(_ route: ChartReaderRoute) -> some View {
        content(route)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
    }

    @ViewBuilder private func content(_ route: ChartReaderRoute) -> some View {
        switch route {
        case .intro(let start):
            ChartIntroductionView(pages: snapshot.introduction, note: snapshot.note, start: start,
                canReadMore: snapshot.story != nil, onDone: { onIntroductionFinished(); dismiss() }, onReadMore: { path.append(.story) })
        case .story:
            if let story = snapshot.story { ChartStoryView(story: story, onDone: { dismiss() }) }
        case .planet(let name):
            if let planet = snapshot.planets.first(where: { $0.name == name }) {
                ChartPlanetView(planet: planet, house: snapshot.houses.first { $0.number == planet.house }, onAsk: onAsk)
            }
        case .house(let number):
            if let house = snapshot.houses.first(where: { $0.number == number }) {
                ChartHouseView(house: house, planets: snapshot.planets.filter { $0.house == number }, onAsk: onAsk)
            }
        case .reading(let id, let lead):
            ReadablePage(id: id, path: .constant([]), lead: lead, onAsk: onAsk,
                         onRead: { path.append(.reading($0, nil)) })
        case .report:
            PersonalReportView(profile: profile, kind: .natal)
        case .studio(let mode):
            ChartStudioView(profile: profile, mode: mode)
        }
    }
}

struct ChartPlanetView: View {
    let planet: ChartSnapshot.Planet
    let house: ChartSnapshot.House?
    let onAsk: (String) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 16) {
                    Text(WesternSky.symbol(planet.name)).font(.system(size: 36)).foregroundStyle(.gold)
                        .frame(width: 52, height: 52).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Eyebrow(planet.house.map { "House \($0)" } ?? "Placement")
                        Text(planet.name).textStyle(.ritual.size(30, lineHeight: 34)).foregroundStyle(.ink)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text([planet.sign, planet.degree, planet.motion].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .textStyle(.todayBody).foregroundStyle(.ink)
                    Text("Western (tropical)").textStyle(.todayCaption).foregroundStyle(.inkMuted)
                    if let nakshatra = planet.nakshatra {
                        Text("Nakshatra \(nakshatra)" + (planet.nakshatraLord.map { ", ruled by \($0)" } ?? ""))
                            .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                    }
                    if let dignity = planet.dignity { Text(dignity).textStyle(.todayCaption).foregroundStyle(.gold) }
                }
                if let house {
                    Hairline()
                    VStack(alignment: .leading, spacing: 8) {
                        Eyebrow("House \(house.number) · \(house.overview.sanskrit)")
                        Text(house.overview.title).textStyle(.ritual.size(22, lineHeight: 27)).foregroundStyle(.ink)
                        if let insight = planet.insight { ChartInsightLines(insight: insight) }
                        else { Text(house.overview.summary).textStyle(.todayBody).foregroundStyle(.ink) }
                        Text("This is the usual reading of \(planet.name) in house \(house.number). The rest of your chart can change how it plays out.")
                            .textStyle(.todayCaption).foregroundStyle(.inkMuted).padding(.top, 4)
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
    let onAsk: (String) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Eyebrow("House \(house.number) · \(house.overview.sanskrit)")
                Text(house.overview.title).textStyle(.ritual.size(28, lineHeight: 33)).foregroundStyle(.ink)
                Text(planets.isEmpty ? "No planets in this house" : "In this house: \(house.planets.joined(separator: ", "))")
                    .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                Text(house.overview.summary).textStyle(.todayBody).foregroundStyle(.ink)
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
                        .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                } else {
                    Text("These are the usual readings for each planet in this house. The rest of your chart can change how they play out.")
                        .textStyle(.todayCaption).foregroundStyle(.inkMuted)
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
            Text(insight.prediction).textStyle(.todayBody).foregroundStyle(.ink)
            line("Strengths", insight.strengths)
            line("Work and money", insight.work)
            line("Watch for", insight.caution)
            line("Advice", insight.advice)
        }
    }
    private func line(_ label: String, _ words: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).textStyle(.todayCaption).foregroundStyle(.inkMuted)
            Text(words).textStyle(.todayBody.size(15, lineHeight: 22)).foregroundStyle(.ink)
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
