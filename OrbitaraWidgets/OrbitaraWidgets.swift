import OrbitaraCore
import SwiftUI
import WidgetKit

// Orbitara on the Home Screen, the Lock Screen and in StandBy: today's reading for the reader's
// sign, and tonight's Moon. The reading comes from the app (it is the same cached daily reading
// every reader of the sign gets); the Moon is worked out here by the shared engine.

@main
struct OrbitaraWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        MoonWidget()
        PlanetWidget()
        SkyLiveWidget()
        if #available(iOS 18.0, *) {
            AskControl()
            MoonControl()
            TodayControl()
        }
    }
}

/// What the app leaves for the widgets in the shared App Group (written by WidgetSnapshot.save
/// in the app, same keys).
struct WidgetSnapshot: Codable {
    var name = ""
    var sign = ""
    var dateKey = ""
    var headline = ""
    var mood = ""
    var luckyColor = ""
    var luckyNumber = 0
    var latitude: Double?
    var longitude: Double?

    static let group = "group.com.orbitara.astrology"
    static let key = "orbitara.widget.snapshot"

    static func load() -> WidgetSnapshot? {
        UserDefaults(suiteName: group)?.data(forKey: key).flatMap { try? JSONDecoder().decode(WidgetSnapshot.self, from: $0) }
    }
}

private func signGlyph(_ sign: String) -> String {
    let glyphs = ["aries": "♈︎", "taurus": "♉︎", "gemini": "♊︎", "cancer": "♋︎", "leo": "♌︎", "virgo": "♍︎",
                  "libra": "♎︎", "scorpio": "♏︎", "sagittarius": "♐︎", "capricorn": "♑︎", "aquarius": "♒︎", "pisces": "♓︎"]
    return glyphs[sign.lowercased()] ?? "✦"
}

// MARK: - Today

struct TodayEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: .now, snapshot: WidgetSnapshot(name: "Asha", sign: "Libra", headline: "A quiet yes is still a yes", mood: "Steady"))
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : TodayEntry(date: .now, snapshot: WidgetSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let entry = TodayEntry(date: .now, snapshot: WidgetSnapshot.load())
        // A new day's reading appears after midnight, once the app has fetched it; checking at
        // midnight keeps yesterday's words from lingering.
        let midnight = Calendar.current.startOfDay(for: Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now)
        completion(Timeline(entries: [entry], policy: .after(midnight)))
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Today", provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
        }
        .configurationDisplayName("Today")
        .description("Your reading for today, at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

struct TodayWidgetView: View {
    let entry: TodayEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme

    private var isToday: Bool {
        guard let key = entry.snapshot?.dateKey, !key.isEmpty else { return false }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return key == f.string(from: entry.date)
    }

    private var headline: String {
        guard let snapshot = entry.snapshot else { return "Open Orbitara to see today's reading" }
        return isToday && !snapshot.headline.isEmpty ? snapshot.headline : "Today's reading is ready in Orbitara"
    }

    var body: some View {
        let sign = entry.snapshot?.sign ?? ""
        Group {
            switch family {
            case .accessoryInline:
                Text("\(signGlyph(sign)) \(headline)")
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(signGlyph(sign)) \(sign.isEmpty ? "Today" : sign)")
                        .font(.system(.caption, design: .serif).weight(.semibold))
                        .widgetAccentable()
                    Text(headline)
                        .font(.system(.body, design: .serif))
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .systemMedium:
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        eyebrow(sign)
                        Text(headline)
                            .font(.system(size: 22, weight: .regular, design: .serif))
                            .foregroundStyle(Palette.ink(scheme))
                            .lineLimit(3)
                            .minimumScaleFactor(0.85)
                        Spacer(minLength: 0)
                    }
                    if let snapshot = entry.snapshot, isToday {
                        VStack(alignment: .leading, spacing: 8) {
                            fact("Mood", snapshot.mood)
                            fact("Colour", snapshot.luckyColor)
                            if snapshot.luckyNumber > 0 { fact("Number", String(snapshot.luckyNumber)) }
                        }
                        .frame(width: 92, alignment: .leading)
                    }
                }
            default:
                VStack(alignment: .leading, spacing: 6) {
                    eyebrow(sign)
                    Spacer(minLength: 0)
                    Text(headline)
                        .font(.system(size: 19, weight: .regular, design: .serif))
                        .foregroundStyle(Palette.ink(scheme))
                        .lineLimit(4)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .containerBackground(for: .widget) {
            scheme == .dark ? Palette.night : Palette.paper
        }
        .widgetURL(URL(string: "orbitara://today"))
    }

    private func eyebrow(_ sign: String) -> some View {
        Text("\(signGlyph(sign)) TODAY\(sign.isEmpty ? "" : " · \(sign.uppercased())")")
            .font(.system(size: 10, weight: .semibold))
            .tracking(1.4)
            .foregroundStyle(Palette.gold)
            .lineLimit(1)
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .medium))
                .tracking(1.2)
                .foregroundStyle(Palette.muted(scheme))
            Text(value.isEmpty ? "—" : value)
                .font(.system(size: 14, design: .serif))
                .foregroundStyle(Palette.ink(scheme))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

// MARK: - Moon

struct MoonEntry: TimelineEntry {
    let date: Date
    let phase: String
    let percent: Int
    let waxing: Bool
    let sign: String
    let nextPhase: String
}

struct MoonProvider: TimelineProvider {
    func placeholder(in context: Context) -> MoonEntry {
        MoonEntry(date: .now, phase: "Waxing Gibbous", percent: 78, waxing: true, sign: "Pisces", nextPhase: "Full Moon in 3 days")
    }

    func getSnapshot(in context: Context, completion: @escaping (MoonEntry) -> Void) {
        completion(entry(at: .now))
    }

    /// One entry an hour for the next day: the Moon moves about half a degree an hour.
    func getTimeline(in context: Context, completion: @escaping (Timeline<MoonEntry>) -> Void) {
        let start = Calendar.current.dateInterval(of: .hour, for: .now)?.start ?? .now
        let entries = (0 ..< 24).compactMap { Calendar.current.date(byAdding: .hour, value: $0, to: start) }.map { entry(at: $0) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(at date: Date) -> MoonEntry {
        let snapshot = WidgetSnapshot.load()
        let moon = Sky.shared.moon(
            latitude: snapshot?.latitude ?? 0,
            longitude: snapshot?.longitude ?? 0,
            zoneId: TimeZone.current.identifier,
            epochMs: Int64(date.timeIntervalSince1970 * 1000),
            placeLabel: ""
        )
        return MoonEntry(date: date, phase: moon.phaseName, percent: Int(moon.illuminatedPercent), waxing: moon.isWaxing,
                         sign: moon.moonSignWestern, nextPhase: MoonPhaseCopy.shared.nextPhaseLine(ageDays: moon.ageDays))
    }
}

struct MoonWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Moon", provider: MoonProvider()) { entry in
            MoonWidgetView(entry: entry)
        }
        .configurationDisplayName("Moon tonight")
        .description("The Moon's phase, how much is lit, its sign, and when the next full or new Moon arrives.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryInline, .accessoryRectangular])
    }
}

struct MoonWidgetView: View {
    let entry: MoonEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme

    /// The SF Symbol for the phase, from how much is lit and whether it is growing.
    private var symbol: String {
        switch entry.percent {
        case ..<3: "moonphase.new.moon"
        case ..<40: entry.waxing ? "moonphase.waxing.crescent" : "moonphase.waning.crescent"
        case ..<60: entry.waxing ? "moonphase.first.quarter" : "moonphase.last.quarter"
        case ..<97: entry.waxing ? "moonphase.waxing.gibbous" : "moonphase.waning.gibbous"
        default: "moonphase.full.moon"
        }
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                VStack(spacing: 1) {
                    Image(systemName: symbol).font(.system(size: 20))
                    Text("\(entry.percent)%").font(.system(size: 11, weight: .semibold))
                }
                .widgetAccentable()
            case .accessoryInline:
                Label("\(entry.phase) · \(entry.percent)%", systemImage: symbol)
            case .accessoryRectangular:
                HStack(spacing: 8) {
                    Image(systemName: symbol).font(.system(size: 26)).widgetAccentable()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.phase).font(.system(.headline, design: .serif))
                        Text("\(entry.percent)% lit" + (entry.sign.isEmpty ? "" : " · in \(entry.sign)"))
                            .font(.caption)
                        Text(entry.nextPhase).font(.caption2).foregroundStyle(Palette.gold).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            default:
                VStack(alignment: .leading, spacing: 4) {
                    Text("MOON TONIGHT")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.4)
                        .foregroundStyle(Palette.gold)
                    Spacer(minLength: 0)
                    Image(systemName: symbol)
                        .font(.system(size: 40, weight: .light))
                        .foregroundStyle(Palette.ink(scheme))
                    Text(entry.phase)
                        .font(.system(size: 17, design: .serif))
                        .foregroundStyle(Palette.ink(scheme))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text("\(entry.percent)% lit" + (entry.sign.isEmpty ? "" : " · \(entry.sign)"))
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.muted(scheme))
                    Text(entry.nextPhase)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Palette.gold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Moon tonight: \(entry.phase), \(entry.percent)% lit\(entry.sign.isEmpty ? "" : ", in \(entry.sign)"). \(entry.nextPhase).")
        .containerBackground(for: .widget) {
            Palette.night
        }
        .environment(\.colorScheme, family == .systemSmall ? .dark : scheme)
        .widgetURL(URL(string: "orbitara://moon"))
    }
}
