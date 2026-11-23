import Foundation

private struct ContentFixtures: Decodable {
    let beats: [String]
    let sourceSHA256: String
    let cases: [ContentFixture]
}
private struct ContentFixture: Decodable {
    struct Expected: Decodable { let title: String; let body: String; let ask: String?; let acceptable: Bool; let route: String }
    struct Read: Decodable { let id: String; let shortName: String; let quote: String?; let minutes: Int; let planet: Bool }
    let id: Int, date: String, name: String?, sign: String?, moon: String?, person: String?, streak: Int, headline: String?, flags: Int
    let question: String?, category: String, openQuestion: String?, away: Int, curiosity: String?, color: String?, number: Int?, practice: String?
    let sun: String?, bigMoon: String?, rising: String?, tension: String?, read: Read?
    let lines: [String: [Expected]], prefills: [String: String?]
    func facts() -> DailyLoopContent.Facts {
        let date = date.split(separator: "-").map { Int($0)! }
        var f = DailyLoopContent.Facts(day: DailyLoopPolicy.Day(year: date[0], month: date[1], day: date[2])!)
        f.firstName = name; f.sign = sign; f.moonSign = moon; f.person = person; f.streak = streak; f.headline = headline
        f.moonChangesSignToday = flags & 1 != 0
        f.privacy = flags & 8 != 0 ? .discreet : .full
        if let question { f.recentQuestion = .init(text: question, category: category) }
        f.openQuestion = openQuestion; f.daysAway = away; f.curiosity = curiosity; f.luckyColor = color; f.luckyNumber = number
        f.practice = practice; f.tension = tension
        let e = DailyLoopContent.Event(id: "fixture_event", title: "A real sky event", subtitle: "The event subtitle...", impact: "First sentence. More detail follows here.")
        if flags & 2 != 0 { f.eventToday = e }
        if flags & 4 != 0 { f.eventTomorrow = .init(id: "fixture_tomorrow", title: e.title, subtitle: e.subtitle, impact: e.impact) }
        if let read { f.read = .init(id: read.id, shortName: read.shortName, quote: read.quote, minutes: read.minutes, planet: read.planet) }
        let signs = ["Aries","Taurus","Gemini","Cancer","Leo","Virgo","Libra","Scorpio","Sagittarius","Capricorn","Aquarius","Pisces"]
        for (point, raw) in [(DailyLoopContent.Point.sun, sun), (.moon, bigMoon), (.rising, rising)] {
            guard let raw else { continue }
            let canonical = signs.first { $0.lowercased() == raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            let moments = canonical.map { sign in (0...2).map { "\(point.label) in \(sign) moment \($0)." } } ?? []
            f.signStories.append(.init(point: point, sign: raw, inLife: moments))
        }
        return f
    }
}
@main enum DailyLoopContentChecks {
    static func main() throws {
        let fixtures = try JSONDecoder().decode(ContentFixtures.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        precondition(fixtures.beats == DailyLoopPolicy.Beat.allCases.map(\.rawValue) && fixtures.sourceSHA256.count == 64)
        var comparisons = 0, linesCompared = 0
        for fixture in fixtures.cases {
            let f = fixture.facts()
            for beat in DailyLoopPolicy.Beat.allCases {
                let expected = fixture.lines[beat.rawValue]!
                let lines = DailyLoopContent.authoredLines(beat, facts: f)
                let source = expected.map { DailyLoopContent.Line(title: $0.title, body: $0.body, ask: $0.ask) }
                precondition(lines == source, "Copy mismatch \(fixture.id) \(beat): \(lines) != \(source)")
                precondition(DailyLoopContent.prefill(beat, facts: f) == (fixture.prefills[beat.rawValue] ?? nil), "Prefill mismatch \(fixture.id) \(beat)")
                for (line, oracle) in zip(lines, expected) {
                    precondition(DailyLoopContent.acceptable(title: line.title, body: line.body) == oracle.acceptable, "External copy guard mismatch")
                }
                if f.privacy == .full {
                    let candidates = DailyLoopContent.candidates(beat, facts: f)
                    precondition(candidates.count == expected.count)
                    for (candidate, oracle) in zip(candidates, expected) {
                        precondition(candidate.destination == referenceDestination(oracle.route, facts: f), "Destination disagrees with Android's actual linkFor")
                    }
                }
                linesCompared += lines.count; comparisons += 1
                for privacy in [DailyLoopContent.Privacy.discreet, .minimal] {
                    var hidden = f; hidden.privacy = privacy
                    for item in DailyLoopContent.candidates(beat, facts: hidden) {
                        let text = item.line.title + item.line.body
                        for secret in [fixture.name, fixture.person, fixture.question, fixture.openQuestion].compactMap({ $0 }) where !secret.isEmpty {
                            precondition(!text.contains(secret), "Private preview disclosed source text")
                        }
                        precondition(item.line.ask == nil)
                        if case .ask(let draft) = item.destination { precondition(draft == nil, "Private draft remained in notification destination") }
                        if privacy == .minimal { precondition(item.line.title == "Orbitara") }
                    }
                }
                for item in DailyLoopContent.candidates(beat, facts: f) {
                    precondition(item.line.title.utf16.count <= 48 && item.line.body.utf16.count <= 120)
                }
            }
        }
        precondition(comparisons == 4096 && linesCompared > 5000)
        for text in ["suicide", "PREGNANCY", "A health question", "How do I stop feeling depressed?"] {
            precondition(DailyLoopContent.isSensitive(text))
        }
        let clipped = DailyLoopContent.clip("One 👩‍👧‍👦 family with e\u{301} and more words", max: 12)
        precondition(!clipped.contains("�") && clipped.utf16.count <= 12)
        precondition(DailyLoopContent.clip("hello", max: 0).isEmpty)
        for text in ["Cosmic energy is here", "Act now before it ends", "Look at this!", "Something {missing}", "An emoji ☀ here"] {
            precondition(!DailyLoopContent.acceptable(title: "Your reading", body: text))
        }
        print("DailyLoop content passed \(comparisons) current Android copy/prefill cases (\(linesCompared) lines), external copy guards, discreet/minimal preview redaction and Unicode clipping. No notifications sent.")
    }
    private static func referenceDestination(_ raw: String, facts: DailyLoopContent.Facts) -> DailyLoopContent.Destination {
        let url = URLComponents(string: raw)!
        func query(_ name: String) -> String? { url.queryItems?.first { $0.name == name }?.value }
        switch url.host {
        case "today": return .today
        case "tarot": return .tarot
        case "journal": return .journal
        case "compatibility": return .compatibility
        case "ask": return .ask(query("prefill"))
        case "sky": return query("event").map { .skyEvent($0) } ?? .sky
        case "read": return .read(query("id")!)
        case "natal":
            let point = DailyLoopContent.Point(rawValue: query("bigthree")!)!
            let rawSign = facts.signStories.first { $0.point == point }!.sign.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return .signStory(point, String(rawSign.prefix(1)).uppercased() + rawSign.dropFirst())
        default: preconditionFailure("Unmapped source notification destination: \(raw)")
        }
    }
}
