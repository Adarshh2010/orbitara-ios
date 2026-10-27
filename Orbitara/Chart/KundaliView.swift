import OrbitaraCore
import SwiftUI

/// The Vedic chart (Android: ui/components/NorthIndianKundaliChart.kt): the North Indian
/// kundali, cast sidereal on the Lahiri ayanamsa with whole-sign houses, drawn from the shared
/// geometry (KundaliChartLayout) so both phones place every rashi and graha in the same house.
struct KundaliView: View {
    let profile: UserProfile

    @Environment(\.colorScheme) private var colorScheme
    @State private var chart: NatalChartData?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let chart, let lagna = KundaliChartLayout.shared.ascendantRashi(chart: chart)?.intValue {
                canvas(chart: chart, lagna: lagna)
                    .aspectRatio(1, contentMode: .fit)
                    .accessibilityLabel(KundaliChartLayout.shared.describe(chart: chart))
                Text("Sidereal zodiac, Lahiri ayanamsa · whole-sign houses · lagna in \(KundaliChartLayout.shared.signLabel(rashi: Int32(lagna)))")
                    .textStyle(.todayCaption)
                    .foregroundStyle(.inkMuted)
            } else {
                Text("Add your birth time and birth place to see your kundali with its lagna.")
                    .textStyle(.todayBody)
                    .foregroundStyle(.inkSecondary)
                    .padding(.vertical, 20)
            }
        }
        .task(id: profile) { chart = Self.cast(profile) }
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
    private static func cast(_ profile: UserProfile) -> NatalChartData? {
        guard let year = Int32(profile.birthYear), (1 ... 12).contains(profile.birthMonth), (1 ... 31).contains(profile.birthDay),
              let lat = profile.latitude, let lon = profile.longitude else { return nil }
        let parts = profile.birthTime.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0 ... 23).contains(parts[0]), (0 ... 59).contains(parts[1]) else { return nil }
        return Sky.shared.castNatal(year: year, month: Int32(profile.birthMonth), day: Int32(profile.birthDay),
                                    time24: profile.birthTime, zoneId: profile.timeZoneId ?? TimeZone.current.identifier,
                                    latitude: lat, longitude: lon)
    }
}

/// Which zodiac the birth chart is drawn in.
enum ChartSystem: String, CaseIterable, Identifiable {
    case western = "Western", vedic = "Vedic"
    var id: String { rawValue }
}
