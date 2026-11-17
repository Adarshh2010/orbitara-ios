import OrbitaraCore

/// What the reader said is on their mind during onboarding, read as topics (Android:
/// data/ReaderFocus.kt). The answer is stored as the chosen labels joined with ", ", and two labels
/// hold commas of their own, so topics are found by their own words rather than by splitting. The
/// first one, in the order the options are shown, leads.
enum ReaderFocus {
    enum Topic: CaseIterable {
        case love, money, path, mind, work

        fileprivate var match: String {
            switch self {
            case .love: "Love"
            case .money: "Money"
            case .path: "life path"
            case .mind: "overactive mind"
            case .work: "Work"
            }
        }

        var planet: String {
            switch self {
            case .love: "Venus"
            case .money: "Jupiter"
            case .path: "Saturn"
            case .mind: "Mercury"
            case .work: "Mars"
            }
        }

        var label: String {
            switch self {
            case .love: "Love"
            case .money: "Money"
            case .path: "Your path"
            case .mind: "Your mind"
            case .work: "Work"
            }
        }
    }

    static func topics(_ coreFocus: String) -> [Topic] {
        Topic.allCases.filter { coreFocus.range(of: $0.match, options: .caseInsensitive) != nil }
    }

    static func primary(_ coreFocus: String) -> Topic? { topics(coreFocus).first }

    /// The first paywall's headline, about what the reader came for rather than about features.
    static func paywallHeadline(_ topic: Topic) -> String {
        switch topic {
        case .love: "What happens next\nfor you in love."
        case .money: "When the money\nturns your way."
        case .path: "Where your path\nis pointing."
        case .mind: "Why your mind\nwon’t rest."
        case .work: "Your next move\nat work."
        }
    }

    /// One true line from the reader's own chart about their topic: "Venus in Scorpio", and what it means.
    struct Line: Equatable {
        let topic: Topic
        let placement: String
        let lead: String
        let body: String
    }

    static func line(_ topic: Topic, sign: String) -> Line {
        let library = PlacementInterpretations.shared
        let reading = switch topic {
        case .love: library.venus(sign: sign)
        case .money: library.jupiter(sign: sign)
        case .path: library.saturn(sign: sign)
        case .mind: library.mercury(sign: sign)
        case .work: library.mars(sign: sign)
        }
        return Line(topic: topic, placement: "\(topic.planet) in \(sign)", lead: reading.essence, body: reading.inDailyLife)
    }

    /// The line for the reader's first topic, in the Western zodiac the reveal speaks; nil without a cast planet.
    static func line(profile: UserProfile, chart: NatalChartData?) -> Line? {
        guard let topic = primary(profile.coreFocus), let chart, let year = Int32(profile.birthYear) else { return nil }
        let western = Sky.shared.westernView(chart: chart, year: year, month: Int32(profile.birthMonth), day: Int32(profile.birthDay))
        guard let planet = western.planets.first(where: { $0.name.caseInsensitiveCompare(topic.planet) == .orderedSame }),
              planet.longitude != 0, planet.longitude.isFinite else { return nil }
        return line(topic, sign: ChartMath.signOf(ChartMath.norm360(planet.longitude)))
    }
}
