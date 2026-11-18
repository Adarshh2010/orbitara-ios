import AppIntents
import OrbitaraCore
import SwiftUI
import WidgetKit

// One planet, chosen by the reader (touch and hold the widget > Edit Widget): the sign it is in
// now, its degree, whether it is retrograde, and when it moves into the next sign. Western
// (tropical) signs, worked out here by the shared engine, so it needs no network and no app open.

enum WidgetPlanet: String, AppEnum, CaseIterable {
    case sun = "Sun", moon = "Moon", mercury = "Mercury", venus = "Venus", mars = "Mars", jupiter = "Jupiter", saturn = "Saturn"

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Planet"
    static let caseDisplayRepresentations: [WidgetPlanet: DisplayRepresentation] = [
        .sun: "Sun", .moon: "Moon", .mercury: "Mercury", .venus: "Venus", .mars: "Mars", .jupiter: "Jupiter", .saturn: "Saturn",
    ]

    var glyph: String {
        switch self {
        case .sun: "☉\u{FE0E}"
        case .moon: "☽\u{FE0E}"
        case .mercury: "☿\u{FE0E}"
        case .venus: "♀\u{FE0E}"
        case .mars: "♂\u{FE0E}"
        case .jupiter: "♃\u{FE0E}"
        case .saturn: "♄\u{FE0E}"
        }
    }

    /// What the planet is read for, in a few plain words.
    var theme: String {
        switch self {
        case .sun: "Who you are becoming"
        case .moon: "How you feel today"
        case .mercury: "Talk, plans and travel"
        case .venus: "Love and what you value"
        case .mars: "Drive and courage"
        case .jupiter: "Growth and luck"
        case .saturn: "Work, limits and patience"
        }
    }
}

struct PlanetWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Planet"
    static let description = IntentDescription("Choose the planet to follow.")

    @Parameter(title: "Planet", default: .mercury)
    var planet: WidgetPlanet
}

struct PlanetEntry: TimelineEntry {
    let date: Date
    let planet: WidgetPlanet
    let sign: String
    let degree: Int
    let retrograde: Bool
    /// "Enters Capricorn Dec 4", or empty when the next sign is months away.
    let next: String
}

private let westernSigns = ["Aries", "Taurus", "Gemini", "Cancer", "Leo", "Virgo",
                            "Libra", "Scorpio", "Sagittarius", "Capricorn", "Aquarius", "Pisces"]

struct PlanetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> PlanetEntry {
        PlanetEntry(date: .now, planet: .mercury, sign: "Sagittarius", degree: 14, retrograde: true, next: "Enters Capricorn Jan 1")
    }

    func snapshot(for configuration: PlanetWidgetIntent, in context: Context) async -> PlanetEntry {
        entry(configuration.planet, at: .now)
    }

    /// Every three hours for a day; the Moon changes sign every two and a half days, the rest slower.
    func timeline(for configuration: PlanetWidgetIntent, in context: Context) async -> Timeline<PlanetEntry> {
        let start = Calendar.current.dateInterval(of: .hour, for: .now)?.start ?? .now
        let entries = stride(from: 0, to: 24, by: 3).compactMap { Calendar.current.date(byAdding: .hour, value: $0, to: start) }
            .map { entry(configuration.planet, at: $0) }
        return Timeline(entries: entries, policy: .atEnd)
    }

    private func longitude(_ planet: WidgetPlanet, at date: Date) -> Double? {
        let engine = PlanetaryTransitEngine.shared
        let jd = engine.julianDay(epochMs: Int64(date.timeIntervalSince1970 * 1000))
        return engine.tropicalLongitudes(jd: jd)[planet.rawValue]?.doubleValue
    }

    private func entry(_ planet: WidgetPlanet, at date: Date) -> PlanetEntry {
        guard let lon = longitude(planet, at: date) else {
            return PlanetEntry(date: date, planet: planet, sign: "", degree: 0, retrograde: false, next: "")
        }
        let index = Int(lon / 30) % 12
        let retrograde = Sky.shared.positions(epochMs: Int64(date.timeIntervalSince1970 * 1000))
            .first { $0.name == planet.rawValue }?.isRetrograde ?? false
        return PlanetEntry(date: date, planet: planet, sign: westernSigns[index], degree: Int(lon.truncatingRemainder(dividingBy: 30)),
                           retrograde: retrograde, next: nextSign(planet, from: date, index: index))
    }

    /// The next sign change: hour by hour for the Moon, day by day for the rest, up to four months.
    private func nextSign(_ planet: WidgetPlanet, from date: Date, index: Int) -> String {
        let (step, limit): (Calendar.Component, Int) = planet == .moon ? (.hour, 80) : (.day, 120)
        for n in 1 ... limit {
            guard let when = Calendar.current.date(byAdding: step, value: n, to: date),
                  let lon = longitude(planet, at: when) else { return "" }
            let now = Int(lon / 30) % 12
            if now != index {
                let format: Date.FormatStyle = planet == .moon ? .dateTime.weekday(.abbreviated).hour().minute() : .dateTime.month(.abbreviated).day()
                return "Enters \(westernSigns[now]) \(when.formatted(format))"
            }
        }
        return ""
    }
}

struct PlanetWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "Planet", intent: PlanetWidgetIntent.self, provider: PlanetProvider()) { entry in
            PlanetWidgetView(entry: entry)
        }
        .configurationDisplayName("Planet")
        .description("Follow one planet: its sign, its degree, whether it is retrograde, and its next move.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct PlanetWidgetView: View {
    let entry: PlanetEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme

    private var name: String { entry.planet.rawValue }
    private var place: String { entry.sign.isEmpty ? "" : "\(entry.degree)° \(entry.sign)" }
    private var motion: String { entry.retrograde ? "Retrograde" : "Direct" }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                VStack(spacing: 0) {
                    Text(entry.planet.glyph).font(.system(size: 18)).widgetAccentable()
                    Text(String(entry.sign.prefix(3))).font(.system(size: 12, weight: .semibold))
                    if entry.retrograde { Text("℞").font(.system(size: 10, weight: .semibold)) }
                }
            case .accessoryInline:
                Text("\(entry.planet.glyph) \(name) in \(entry.sign)\(entry.retrograde ? " ℞" : "")")
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(entry.planet.glyph) \(name.uppercased())\(entry.retrograde ? " ℞" : "")")
                        .font(.system(size: 11, weight: .semibold))
                        .widgetAccentable()
                    Text(place).font(.system(.headline, design: .serif))
                    Text(entry.next.isEmpty ? motion : entry.next).font(.caption2).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            default:
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(name.uppercased())
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(1.4)
                            .foregroundStyle(Palette.gold)
                        Spacer(minLength: 0)
                        Text(entry.planet.glyph)
                            .font(.system(size: 18))
                            .foregroundStyle(Palette.gold)
                    }
                    Spacer(minLength: 0)
                    Text("in \(entry.sign)")
                        .font(.system(size: 22, weight: .regular, design: .serif))
                        .foregroundStyle(Palette.ink(scheme))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("\(entry.degree)° · \(motion)")
                        .font(.system(size: 12))
                        .foregroundStyle(entry.retrograde ? Palette.gold : Palette.muted(scheme))
                    Text(entry.next.isEmpty ? entry.planet.theme : entry.next)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Palette.muted(scheme))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) in \(entry.sign), \(entry.degree) degrees, \(motion.lowercased()). \(entry.next)")
        .containerBackground(for: .widget) {
            Palette.night
        }
        .environment(\.colorScheme, family == .systemSmall ? .dark : scheme)
        .widgetURL(URL(string: "orbitara://natal"))
    }
}
