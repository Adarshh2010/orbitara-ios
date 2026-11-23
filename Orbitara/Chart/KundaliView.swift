import Combine
import OrbitaraCore
import SwiftUI

/// The Vedic chart (Android: ui/components/NorthIndianKundaliChart.kt): the North Indian
/// kundali, cast sidereal on the Lahiri ayanamsa with whole-sign houses, drawn from the shared
/// geometry (KundaliChartLayout) so both phones place every rashi and graha in the same house.
struct KundaliView: View {
    let profile: UserProfile
    let onRead: (ChartReaderRoute, ChartSnapshot) -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var cast: (key: ChartProfileKey, chart: NatalChartData?, snapshot: ChartSnapshot?)?
    @State private var today = DailyHoroscopeService.dateKey()

    var body: some View {
        let key = ChartProfileKey(profile: profile)
        VStack(alignment: .leading, spacing: 10) {
            if cast?.key != key {
                ProgressView("Calculating your kundali")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            } else if let chart = cast?.chart, let snapshot = cast?.snapshot,
                      let lagna = KundaliChartLayout.shared.ascendantRashi(chart: chart)?.intValue {
                canvas(chart: chart, lagna: lagna)
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        GeometryReader { geometry in
                            Color.clear.contentShape(Rectangle()).gesture(SpatialTapGesture().onEnded { tap in
                                let size = geometry.size
                                guard size.width > 0, size.height > 0,
                                      let house = KundaliChartLayout.shared.houseAtPoint(
                                        x: Float(tap.location.x / size.width), y: Float(tap.location.y / size.height)) else { return }
                                onRead(.house(Int(house.intValue)), snapshot)
                            })
                        }.accessibilityHidden(true)
                    }
                    .accessibilityLabel(KundaliChartLayout.shared.describe(chart: chart))
                Text("Sidereal zodiac, Lahiri ayanamsa · whole-sign houses · lagna in \(KundaliChartLayout.shared.signLabel(rashi: Int32(lagna)))")
                    .textStyle(.todayCaption)
                    .foregroundStyle(.inkMuted)
                ObservatorySignature(surface: .birthChart, calculation: snapshot.calculation)
                if let periods = dasha(for: chart) {
                    dashaReading(periods)
                }
                placementLinks(snapshot)
            } else {
                Text("Add your birth time and birth place to see your kundali with its lagna.")
                    .textStyle(.todayBody)
                    .foregroundStyle(.inkSecondary)
                    .padding(.vertical, 20)
            }
        }
        .task(id: key) {
            let chart = Self.castChart(profile)
            cast = (key, chart, chart.flatMap(Self.readingSnapshot))
            today = DailyHoroscopeService.dateKey()
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active { today = DailyHoroscopeService.dateKey() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)
            .merge(with: NotificationCenter.default.publisher(for: .NSCalendarDayChanged))) { _ in
            today = DailyHoroscopeService.dateKey()
        }
    }

    private func placementLinks(_ snapshot: ChartSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Vedic placements").textStyle(.editorialTitle).accessibilityAddTraits(.isHeader)
            ForEach(snapshot.planets) { planet in
                Hairline()
                Button { onRead(.planet(planet.name), snapshot) } label: {
                    ChartPlacementRow(planet: planet, locked: !ChartReadingAccessBridge.planetOpen(planet.name))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Read this Vedic placement")
            }
            DisclosureGroup("Vedic houses") {
                ForEach(snapshot.houses) { house in
                    Button { onRead(.house(house.number), snapshot) } label: {
                        LabeledContent("House \(house.number)", value: house.overview.sanskrit)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .textStyle(.todayBody)
            .padding(.vertical, 8)
        }
        .tint(.gold)
    }

    private func dasha(for chart: NatalChartData) -> VimshottariDasha.Reading? {
        guard let year = Int32(profile.birthYear),
              let month = Int32(exactly: profile.birthMonth), let day = Int32(exactly: profile.birthDay) else { return nil }
        return VimshottariDasha.shared.reading(chart: chart, year: year, month: month, day: day, todayKey: today)
    }

    private func dashaReading(_ periods: VimshottariDasha.Reading) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Planetary periods")
                .textStyle(.heroHeadline.size(24))
                .accessibilityAddTraits(.isHeader)
            Text("Vimshottari dasha · Birth Moon in \(periods.nakshatra)")
                .textStyle(.todayCaption)
                .foregroundStyle(.inkSecondary)
            periodRow("Current mahadasha", value: periods.main)
            if let sub = periods.sub { periodRow("Current antardasha", value: sub) }
            if let next = periods.next { periodRow("Next mahadasha", value: next) }
        }
        .foregroundStyle(.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.cardInset, in: RoundedRectangle(cornerRadius: 16))
        .padding(.vertical, 8)
    }

    private func periodRow(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            Text(value).textStyle(.todayBody)
        }
        .accessibilityElement(children: .combine)
    }

    private func canvas(chart: NatalChartData, lagna: Int) -> some View {
        let layout = KundaliChartLayout.shared
        let bodies = layout.chartBodies(chart: chart)
        let ink = Color.ink
        let gold = Color.gold
        return Canvas { context, size in
            let side = min(size.width, size.height)
            func p(_ pt: KundaliChartLayout.Pt) -> CGPoint { CGPoint(x: CGFloat(pt.x) * side, y: CGFloat(pt.y) * side) }

            // The lagna house, softly lit.
            if let first = layout.housePolygons.first {
                var path = Path()
                path.move(to: p(first[0]))
                first.dropFirst().forEach { path.addLine(to: p($0)) }
                path.closeSubpath()
                context.fill(path, with: .color(gold.opacity(0.12)))
            }
            for polygon in layout.housePolygons {
                var path = Path()
                path.move(to: p(polygon[0]))
                polygon.dropFirst().forEach { path.addLine(to: p($0)) }
                path.closeSubpath()
                context.stroke(path, with: .color(ink.opacity(0.55)), lineWidth: 1)
            }
            context.stroke(Path(CGRect(x: 0.5, y: 0.5, width: side - 1, height: side - 1)), with: .color(gold), lineWidth: 1.5)

            for house in 1 ... 12 {
                let rashi = Int(layout.signInHouse(ascendantRashi: Int32(lagna), house: Int32(house)))
                let anchor = layout.signAnchors[house - 1]
                context.draw(Text("\(rashi)").font(.system(size: side * 0.034, weight: .medium, design: .serif)).foregroundStyle(gold),
                             at: p(anchor))
                let names = bodies.filter { Int($0.house) == house }.map { layout.vedicAbbreviation(name: $0.name) + ($0.isRetrograde ? "ᴿ" : "") }
                guard !names.isEmpty else { continue }
                let rows = stride(from: 0, to: names.count, by: 3).map { names[$0 ..< min($0 + 3, names.count)].joined(separator: " ") }
                let start = layout.planetAnchors[house - 1]
                let lineHeight = side * 0.042
                for (i, row) in rows.enumerated() {
                    let y = CGFloat(start.y) * side + (CGFloat(i) - CGFloat(rows.count - 1) / 2) * lineHeight
                    context.draw(Text(row).font(.system(size: side * 0.036, weight: house == 1 ? .semibold : .regular, design: .serif)).foregroundStyle(ink),
                                 at: CGPoint(x: CGFloat(start.x) * side, y: y))
                }
            }
        }
    }

    /// The chart before the Western view: sidereal, as the kundali is read.
    private static func castChart(_ profile: UserProfile) -> NatalChartData? {
        guard let year = Int32(profile.birthYear), (1 ... 9999).contains(year),
              (1 ... 12).contains(profile.birthMonth), (1 ... 31).contains(profile.birthDay),
              let time = BirthClock.shared.normalize(raw: profile.birthTime),
              let zone = profile.timeZoneId, let lat = profile.latitude, let lon = profile.longitude,
              (-90...90).contains(lat), (-180...180).contains(lon) else { return nil }
        return Sky.shared.castNatal(year: year, month: Int32(profile.birthMonth), day: Int32(profile.birthDay),
                                    time24: time, zoneId: zone,
                                    latitude: lat, longitude: lon)
    }

    private static func readingSnapshot(_ chart: NatalChartData) -> ChartSnapshot? {
        let explorer = NatalExplorer.shared
        let details = KundaliChartLayout.shared.chartBodies(chart: chart).map { explorer.planet(p: $0) }
        guard let sun = details.first(where: { $0.name == "Sun" })?.sign else { return nil }
        let planets = details.map { detail in
            let insight = detail.insight.map {
                ChartSnapshot.Insight(prediction: $0.prediction, strengths: $0.strengths, work: $0.work,
                    caution: $0.caution, advice: $0.advice)
            }
            return ChartSnapshot.Planet(name: detail.name, sign: detail.sign, longitude: detail.longitude,
                retrograde: detail.retrograde, house: detail.house.map { Int($0.intValue) }, degree: detail.degree,
                dignity: detail.dignity, motion: detail.motion, nakshatra: detail.nakshatra,
                nakshatraLord: detail.nakshatraLord, insight: insight, question: detail.question,
                planetRead: detail.planetRead, houseRead: detail.houseRead)
        }
        let houses = (1...12).map { number in
            let house = explorer.house(number: Int32(number), planets: details)
            let summary = house.overview
            return ChartSnapshot.House(number: number, overview: .init(sanskrit: summary.sanskrit,
                title: summary.title, summary: summary.summary, themes: summary.themes), planets: house.planets,
                question: house.question, readable: house.readable)
        }
        let calculation = chart.calculation.map {
            ChartSnapshot.Calculation(origin: $0.origin, calculatedAtMs: $0.calculatedAtMs,
                referenceFrame: "sidereal_lahiri", engineVersion: $0.engineVersion)
        }
        return ChartSnapshot(sun: sun, moon: planets.first(where: { $0.name == "Moon" })?.sign,
            rising: chart.ascendant, ascendant: chart.getPlanet(name: "Ascendant")?.longitude, timeUnknown: false,
            hasHouses: true, note: nil, planets: planets, houses: houses, angles: [], introduction: [],
            story: nil, calculation: calculation)
    }
}

/// Which zodiac the birth chart is drawn in.
enum ChartSystem: String, CaseIterable, Identifiable {
    case western = "Western", vedic = "Vedic"
    var id: String { rawValue }
}
