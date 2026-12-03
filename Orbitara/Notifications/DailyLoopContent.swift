import Foundation

/// Authored notification content only. No persistence, network calls, scheduling or automatic Ask.
nonisolated enum DailyLoopContent {
    typealias Beat = DailyLoopPolicy.Beat
    enum Privacy: String, Codable, CaseIterable, Sendable { case full, discreet, minimal }
    enum Point: String, Codable, CaseIterable, Sendable { case sun, moon, rising
        var label: String { switch self { case .sun: "Sun"; case .moon: "Moon"; case .rising: "Rising" } }
    }
    struct Question: Equatable, Sendable { let text: String; let category: String }
    struct Event: Equatable, Sendable { let id: String; let title: String; let subtitle: String; let impact: String }
    struct SignStory: Equatable, Sendable { let point: Point; let sign: String; let inLife: [String] }
    struct Read: Equatable, Sendable { let id: String; let shortName: String; let quote: String?; let minutes: Int; let planet: Bool }
    /// A planet's real house in their chart today, and one thing they may recognise.
    struct Notice: Equatable, Sendable { let planet: String; let house: String; let line: String; let ask: String }
    struct Facts: Sendable {
        let day: DailyLoopPolicy.Day
        var firstName: String?
        var sign: String?
        var moonSign: String?
        var moonChangesSignToday = false
        var person: String?
        var streak = 0
        var headline: String?
        var recentQuestion: Question?
        var openQuestion: String?
        var eventToday: Event?
        var eventTomorrow: Event?
        var daysAway = 0
        var privacy = Privacy.discreet
        var curiosity: String?
        var luckyColor: String?
        var luckyNumber: Int?
        var practice: String?
        var signStories: [SignStory] = []
        /// Resolved from the shared library by the owned-facts adapter.
        var read: Read?
        var tension: String?
        var notice: Notice?
    }
    enum Destination: Codable, Equatable, Sendable {
        case today, tarot, journal, compatibility, sky
        case skyEvent(String), signStory(Point, String), read(String), ask(String?)
    }
    struct Line: Equatable, Codable, Sendable {
        let title: String
        let body: String
        var ask: String?
    }
    struct Candidate: Equatable, Sendable { let line: Line; let destination: Destination }
    private static let signs = ["Aries", "Taurus", "Gemini", "Cancer", "Leo", "Virgo", "Libra", "Scorpio", "Sagittarius", "Capricorn", "Aquarius", "Pisces"]
    private static let moonLines = [
        "Short fuses, fast starts. A good day to begin, a bad one to argue.", "Slow pays today. Rushing is what costs you.",
        "Messages fly. Say a little less than you want to.", "Home pulls at you. Call the person you keep meaning to.",
        "You'll want to be seen today. Let yourself.", "Fix one small thing. It will feel like ten.",
        "Decisions wobble. Sleep on the big one.", "Feelings run deep and quiet. Don't force the talk.",
        "Restless. Plan something to look forward to.", "Work rewards you today. Feelings can wait till tonight.",
        "Do it your way. People come around.", "A soft day. Trust the hunch, then check the facts.",
    ]
    private static let sensitive = ["intimacy", "health", "sex", "pregnan", "divorce", "cheat", "affair", "death", "suicide", "depress"]
    static func isSensitive(_ text: String, category: String = "") -> Bool {
        let joined = (text + " " + category).lowercased()
        return sensitive.contains { joined.contains($0) }
    }
    private static func moonLine(_ sign: String?) -> String? {
        sign.flatMap { signs.firstIndex(of: $0) }.map { moonLines[$0] }
    }
    private static func upperFirst(_ text: String) -> String { text.first.map { String($0).uppercased() + text.dropFirst() } ?? text }
    private static func lowerFirst(_ text: String) -> String { text.first.map { String($0).lowercased() + text.dropFirst() } ?? text }
    private static func trim(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private static func dayName(_ day: DailyLoopPolicy.Day) -> String {
        ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"][Int((day.epochDay + 4) % 7)]
    }
    private static func lord(_ day: DailyLoopPolicy.Day) -> String {
        ["The Sun", "The Moon", "Mars", "Mercury", "Jupiter", "Venus", "Saturn"][Int((day.epochDay + 4) % 7)]
    }
    static func selfPick(_ f: Facts) -> (SignStory, Int)? {
        let options = [Point.moon, .rising, .sun].compactMap { point in
            f.signStories.first { $0.point == point && signs.contains(upperFirst(trim($0.sign).lowercased())) }
        }
        guard !options.isEmpty else { return nil }
        let day = Int(f.day.epochDay)
        return (options[day % options.count], (day / options.count) % 3)
    }

    /// Full preview wording mirrors Android. Delivery must use candidates(), which also applies the
    /// reader's privacy choice and strips private drafts from discreet/minimal destinations.
    static func authoredLines(_ beat: Beat, facts f: Facts) -> [Line] {
        let name = f.firstName, sign = f.sign
        switch beat {
        case .glance:
            var lines: [Line] = []
            if let h = f.headline.map(trim), (1...90).contains(h.utf16.count) {
                lines.append(Line(title: h, body: sign.map { "Your \($0) reading is ready, with the placement behind it." } ?? "Your reading is ready, with the placement behind it."))
            }
            if let moon = f.moonSign, let line = moonLine(moon) {
                lines.append(Line(title: name.map { "\($0), the Moon is in \(moon)" } ?? "The Moon is in \(moon)", body: line))
            }
            if let color = f.luckyColor.map(trim), !color.isEmpty {
                lines.append(Line(title: name.map { "Good morning, \($0)" } ?? "Good morning", body: "Your colour today is \(upperFirst(color)). Your reading says what to do with the day."))
            }
            if let sign { lines.append(Line(title: "\(sign), today is worth reading", body: "One thing to lean into, one to let go. Thirty seconds.")) }
            lines.append(Line(title: "Before your day starts", body: "See what today holds for love, work and money."))
            return lines
        case .lucky:
            guard let rawColor = f.luckyColor.map(trim), !rawColor.isEmpty, let n = f.luckyNumber, (1...9).contains(n) else { return [] }
            let color = upperFirst(rawColor), planet = lord(f.day)
            var lines = [Line(title: "Your colour today: \(color)", body: "Your number is \(n). \(dayName(f.day)) belongs to \(planet); here's why.")]
            if let sign { lines.append(Line(title: "\(sign), wear \(color) today", body: "And keep \(n) in mind. Both come from \(planet) and today's Moon.")) }
            lines.append(Line(title: "Today's number is \(n)", body: "Your colour is \(color). See what they mean for your day."))
            return lines
        case .practice:
            guard let p = f.practice.map(trim), (8...110).contains(p.utf16.count) else { return [] }
            return [Line(title: name.map { "\($0), one small thing today" } ?? "One small thing for today", body: p),
                    Line(title: "Today's one thing", body: p), Line(title: "A small thing that changes the day", body: p)]
        case .selfNote:
            guard let (story, moment) = selfPick(f), story.inLife.indices.contains(moment) else { return [] }
            let life = trim(story.inLife[moment]), s = upperFirst(trim(story.sign).lowercased())
            let title = switch story.point { case .sun: "You're a \(s) Sun"; case .moon: "Your Moon is in \(s)"; case .rising: "Your Rising sign is \(s)" }
            return [Line(title: title, body: clip("That's why " + lowerFirst(life), max: 110)), Line(title: "\(story.point.label) in \(s), in real life", body: clip(life, max: 110))]
        case .notice:
            // Trust and secrets stay off a lock screen set to private.
            guard let n = f.notice, f.privacy == .full else { return [] }
            return [Line(title: "\(n.planet) is in your \(n.house) house", body: n.line, ask: n.ask),
                    Line(title: name.map { "\($0), does this sound like you?" } ?? "Does this sound like you?", body: "\(n.line) \(n.planet), your \(n.house) house.", ask: n.ask)]
        case .tense:
            guard let t = f.tension.map(trim), !t.isEmpty else { return [] }
            return [Line(title: "A tense sky today", body: clip(t, max: 110)), Line(title: name.map { "Go gently today, \($0)" } ?? "Go gently today", body: clip(t, max: 110))]
        case .read:
            guard let r = f.read else { return [] }
            let quote = r.quote.map { clip("“\(trim($0))”", max: 110) }
            var lines: [Line] = []
            if r.planet, let quote { lines.append(Line(title: "\(dayName(f.day)) is \(r.shortName)'s day", body: quote)) }
            if let quote { lines.append(Line(title: "The story of \(r.shortName)", body: quote)) }
            lines.append(Line(title: "The story of \(r.shortName)", body: "The old myth, the real stars, and what it means in your chart. \(r.minutes) min."))
            return lines
        case .card:
            return [Line(title: "Your card is face down", body: "It's been waiting since midnight. Turn it over."),
                    Line(title: "One card for today", body: "Hold one question in your head, then tap."),
                    Line(title: name.map { "\($0), your card is in" } ?? "Your card is in", body: "Drawn for today only. Tomorrow it's a different one."),
                    Line(title: "Pull today's card", body: "Some days it's the Tower. Most days it isn't.")]
        case .sky:
            var lines: [Line] = []
            if let e = f.eventToday {
                let sentence = firstSentence(e.impact)
                lines.append(Line(title: "Today: \(e.title)", body: sentence.isEmpty ? e.subtitle : sentence))
            }
            if let e = f.eventTomorrow {
                lines.append(Line(title: "Tomorrow: \(e.title)", body: "\(e.subtitle.replacingOccurrences(of: #"\.+$"#, with: "", options: .regularExpression)). What it means for \(sign ?? "you")."))
            }
            if let moon = f.moonSign {
                let line = moonLine(moon)
                if f.moonChangesSignToday { lines.append(Line(title: "The Moon moves into \(moon) today", body: line ?? "Moods shift with it. See what changes for you.")) }
                else if let line { lines.append(Line(title: "Moon in \(moon)", body: line)) }
            }
            return lines
        case .person:
            guard let p = f.person else { return [] }
            var lines: [Line] = []
            if let moon = f.moonSign { lines.append(Line(title: "You and \(p), tonight", body: "Moon in \(moon). One thing to say, one to leave unsaid.")) }
            lines.append(Line(title: "Thinking about \(p)?", body: "Your two charts have something to say about this week."))
            lines.append(Line(title: "\(p) and you", body: "Ask what today's sky changes between you two."))
            return lines
        case .askThread:
            var lines: [Line] = []
            if let q = f.openQuestion, f.privacy == .full, !isSensitive(q) { lines.append(Line(title: "You left one question open", body: "“\(clip(q, max: 90))”")) }
            if f.recentQuestion == nil, f.openQuestion == nil, let c = f.curiosity, f.privacy == .full {
                lines.append(Line(title: "A question worth asking today", body: "“\(clip(c, max: 80))” Your chart can speak to it."))
                lines.append(Line(title: name.map { "\($0), one for today" } ?? "One question for today", body: "“\(clip(c, max: 80))”"))
            }
            if let q = f.recentQuestion {
                lines.append(f.privacy != .full || isSensitive(q.text, category: q.category)
                    ? Line(title: "About your last question", body: "Today's sky adds something to the answer.")
                    : Line(title: "About what you asked…", body: "“\(clip(q.text, max: 70))” Today adds something to the answer."))
            }
            return lines
        case .streak:
            guard f.streak >= 2 else { return [] }
            let n = f.streak
            var lines: [Line] = []
            if n < Int.max, [7,14,21,30,50,75,100,150,200,365].contains(n + 1) {
                lines.append(Line(title: "Tomorrow is day \(n + 1)", body: "Open tonight to keep the run going. Day \(n + 1) is a milestone."))
            }
            lines += [Line(title: "\(n) days and counting", body: "Open tonight to keep it going."), Line(title: "Your \(n)-day streak ends at midnight", body: "Ten seconds is enough. Your reading is waiting.")]
            return lines
        case .journal:
            var lines = [Line(title: "What special happened today?", body: "Write it down before it fades. One line is enough."),
                         Line(title: "What made you happy today?", body: "Even something small counts. Write one line."),
                         Line(title: "One good thought before bed", body: "Write one positive thing about today."),
                         Line(title: "What are you grateful for tonight?", body: "One line, just for you."),
                         Line(title: "Who made your day better?", body: "Write their name, and why."),
                         Line(title: "One line before bed?", body: "Write what today was really about. Tomorrow's reading lands better.")]
            if let moon = f.moonSign { lines.append(Line(title: "How did today actually go?", body: "The Moon was in \(moon). Did you feel it? One line is enough.")) }
            return lines
        case .weekAhead:
            return [Line(title: name.map { "Your week ahead, \($0)" } ?? "Your week ahead", body: "Seven days, one screen. See which day to plan around."),
                    Line(title: "Before Monday starts", body: "Your week, read from your chart. Two minutes now saves a bad Wednesday.")]
        case .askHook:
            var result = hooks(name: name, sign: sign), random = JavaLoopRandom(seed: f.day.epochDay)
            for size in stride(from: result.count, through: 2, by: -1) { result.swapAt(size - 1, random.bounded(size)) }
            return result
        case .match:
            var lines: [Line] = []
            if let p = f.person { lines.append(Line(title: "You and \(p), in numbers", body: "See your match: love, trust, talk and the long run.")) }
            lines += [Line(title: "Check your match with your soulmate", body: "Their birthday is all it takes. Checking is free."),
                      Line(title: "Are you two actually compatible?", body: "Enter their birthday and see your match in seconds."),
                      Line(title: "The one you keep thinking about", body: "See how your signs fit, and where you clash."),
                      Line(title: "Love, trust, talk, the long run", body: "See where you and them match. It's free to check.")]
            return lines
        case .winBack:
            let d = max(2, f.daysAway), changes = max(1, Int(Double(max(2, f.daysAway)) / 2.3))
            return [Line(title: name.map { "It's been \(d) days, \($0)" } ?? "It's been \(d) days", body: "The Moon has changed sign \(changes) \(changes == 1 ? "time" : "times") since. Here's where it is now."),
                    Line(title: "Your chart kept moving", body: "\(changes) Moon sign \(changes == 1 ? "change" : "changes") since you last looked. Catch up in twenty seconds.")]
        }
    }

    private static func hooks(name: String?, sign: String?) -> [Line] {
        [Line(title: "Why did you have to go through so much?", body: "Ask what your chart says about the hard years, and when they ease.", ask: "Why have I had to struggle so much, and when does it finally ease?"),
         Line(title: "Who is coming into your life soon?", body: "Ask about the next three months. Your chart answers.", ask: "Who is coming into my life in the next 3 months?"),
         Line(title: name.map { "\($0), why is all this happening?" } ?? "Why is all this happening to you?", body: "Ask your chart what this phase is really about.", ask: "Why is all of this happening to me right now?"),
         Line(title: "Big changes in the next 6 months?", body: "Ask what's coming, and which month it starts.", ask: "What major changes are coming in the next 6 months?"),
         Line(title: "Is someone quietly interested in you?", body: "Ask what your chart says about love right now.", ask: "Is someone interested in me right now?"),
         Line(title: "When does your luck finally turn?", body: "Ask your chart for the month to watch.", ask: "When does my luck finally turn?"),
         Line(title: "Will this year end better than it began?", body: "Ask what the rest of the year holds for you.", ask: "Will this year end better than it started for me?"),
         Line(title: "Is your money about to change?", body: "Ask when your income finally moves.", ask: "When will my income finally jump?"),
         Line(title: "Are you about to meet someone important?", body: "Ask what your chart says about the next few months.", ask: "Am I going to meet someone important soon?"),
         Line(title: "What is really holding you back?", body: "Ask your chart. The answer is specific to you.", ask: "What is really blocking me right now?"),
         Line(title: "Which month changes things for you?", body: "Ask your chart for this year's turning point.", ask: "Which month this year will change things for me?"),
         Line(title: "Thinking about someone?", body: "Ask what your chart says about the two of you.", ask: "What does my chart say about the person on my mind?"),
         Line(title: "Is a new job coming your way?", body: "Ask when, and what kind of work.", ask: "Is a new job coming my way this year?"),
         Line(title: sign.map { "\($0), are you on the right path?" } ?? "Are you on the right path?", body: "Ask your chart where you're headed.", ask: "Am I on the right path right now?"),
         Line(title: "\(name ?? "You"), a year from today", body: "Ask what your life looks like twelve months from now.", ask: "What will my life look like a year from today?")]
    }
    static func prefill(_ beat: Beat, facts f: Facts) -> String? {
        switch beat {
        case .person: return f.person.map { "What should I know about me and \($0) today?" }
        case .askThread:
            if let q = f.openQuestion, !isSensitive(q) { return q }
            if let q = f.recentQuestion {
                return isSensitive(q.text, category: q.category) ? "What has changed since my last question?" : "Has anything changed since I asked: “\(clip(q.text, max: 160))”?"
            }
            return f.privacy == .full ? f.curiosity : nil
        case .weekAhead: return "What does my week ahead look like, day by day?"
        default: return nil
        }
    }

    static func clip(_ text: String, max limit: Int) -> String {
        guard limit > 0 else { return "" }
        let text = trim(text).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        guard text.utf16.count > limit else { return text }
        // Match Android's UTF-16 budget while preserving complete Unicode scalars on iOS.
        let search = text.prefix(whileWithinUTF16: limit)
        var cut = text.prefix(whileWithinUTF16: limit - 1)
        if let space = search.lastIndex(of: " "), search[..<space].utf16.count > limit / 2 { cut = String(search[..<space]) }
        return cut.trimmingCharacters(in: CharacterSet(charactersIn: ",;: ")) + "…"
    }
    private static func firstSentence(_ text: String) -> String {
        let text = trim(text)
        if let range = text.range(of: #"[.!?](\s|$)"#, options: .regularExpression), let punctuation = text[range].first {
            return clip(String(text[..<range.lowerBound]) + String(punctuation), max: 100)
        }
        return clip(text, max: 100)
    }
    static func acceptable(title: String, body: String) -> Bool {
        let t = trim(title), b = trim(body), joined = (t + " " + b).lowercased()
        guard (4...48).contains(t.utf16.count), (8...120).contains(b.utf16.count) else { return false }
        let banned = ["cosmic", "universe", "energy", "energies", "vibe", "journey", "unlock", "delve", "embrace", "celestial", "divine", "destiny awaits", "the stars say", "don't miss", "dont miss", "act now", "limited time", "!", "{", "}"]
        return !banned.contains(where: joined.contains) && !joined.unicodeScalars.contains {
            (0x1F000...0x1FAFF).contains($0.value) || (0x2600...0x27BF).contains($0.value) || (0x2B00...0x2BFF).contains($0.value) || $0.value == 0xFE0F
        }
    }

    static func candidates(_ beat: Beat, facts f: Facts) -> [Candidate] {
        var lines = authoredLines(beat, facts: f)
        // An open thread still has a meaningful discreet destination when its private text is
        // omitted. It must not disappear merely because there is no previous-question record.
        if beat == .askThread, f.privacy != .full, lines.isEmpty, f.openQuestion != nil { lines = [Line(title: "About your last question", body: "Open Orbitara to pick it up.")] }
        return lines.map { line in
            let destination: Destination
            switch beat {
            case .glance, .streak, .winBack, .lucky, .practice, .tense: destination = .today
            case .card: destination = .tarot
            case .journal: destination = .journal
            case .match: destination = .compatibility
            case .sky: destination = (f.eventToday ?? f.eventTomorrow).map { .skyEvent($0.id) } ?? .sky
            case .selfNote: destination = selfPick(f).map { .signStory($0.0.point, upperFirst(trim($0.0.sign).lowercased())) } ?? .today
            case .read: destination = f.read.map { .read($0.id) } ?? .today
            case .askHook, .notice, .person, .askThread, .weekAhead: destination = .ask(f.privacy == .full ? line.ask ?? prefill(beat, facts: f) : nil)
            }
            guard f.privacy != .full else {
                return Candidate(line: Line(title: clip(line.title, max: 48), body: clip(line.body, max: 120), ask: line.ask), destination: destination)
            }
            let title: String
            if f.privacy == .minimal { title = "Orbitara" }
            else {
                title = switch beat {
                case .card: "Your card is ready"
                case .journal: "A moment for your journal"
                case .person, .askThread, .askHook, .notice, .weekAhead: "A question for today"
                case .match: "Your compatibility"
                case .sky, .tense: "A moment in the sky"
                case .read: "A story for today"
                default: "Your reading is ready"
                }
            }
            return Candidate(line: Line(title: title, body: "Something new for you today"), destination: destination)
        }
    }
}

private extension String {
    nonisolated func prefix(whileWithinUTF16 limit: Int) -> String {
        var result = "", count = 0
        for character in self {
            let size = String(character).utf16.count
            guard count + size <= limit else { break }
            result.append(character); count += size
        }
        return result
    }
}
