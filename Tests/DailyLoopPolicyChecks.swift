import Foundation

private struct FixtureFile: Decodable {
    let beats: [String]
    let androidSourceSHA256: String
    let cases: [Fixture]
}
private struct Fixture: Decodable {
    struct Expected: Decodable { let beat: String; let minute: Int }
    let id: Int, year: Int, month: Int, day: Int
    let name: String?, frequency: String
    let away: Int, eligible: Int, flags: Int, streak: Int, yesterday: Int
    let morning: Int, evening: Int, learnedMorning: Int?, learnedEvening: Int?
    let pinnedMorning: Bool, pinnedEvening: Bool
    let stats: [[Int]], expected: [Expected]
    func context() -> DailyLoopPolicy.Context {
        var result = DailyLoopPolicy.Context(day: DailyLoopPolicy.Day(year: year, month: month, day: day)!, firstName: name)
        result.frequency = switch frequency {
        case "ALL": .all
        case "PERSONALIZED_ONLY": .personalizedOnly
        case "MINIMAL": .minimal
        case "OFF": .off
        default: preconditionFailure("Unknown source frequency")
        }
        result.daysAway = away
        let beats = DailyLoopPolicy.Beat.allCases
        result.eligible = Set(beats.enumerated().compactMap { eligible & (1 << $0.offset) != 0 ? $0.element : nil })
        result.yesterday = Set(beats.enumerated().compactMap { yesterday & (1 << $0.offset) != 0 ? $0.element : nil })
        result.hasPerson = flags & 1 != 0
        result.hasOpenQuestion = flags & 2 != 0
        result.hasRecentQuestion = flags & 4 != 0
        result.eventToday = flags & 8 != 0
        result.eventTomorrow = flags & 16 != 0
        result.tension = flags & 32 != 0
        result.recentJournal = flags & 64 != 0
        result.tarotEnabled = flags & 128 != 0
        result.streak = streak; result.preferredMorning = morning; result.preferredEvening = evening
        result.morningFollowsRoutine = !pinnedMorning; result.eveningFollowsRoutine = !pinnedEvening
        result.typicalMorningHour = learnedMorning; result.typicalEveningHour = learnedEvening
        precondition(stats.count == beats.count)
        for (index, beat) in beats.enumerated() {
            result.engagement[beat] = DailyLoopPolicy.Engagement(sent: stats[index][0], opened: stats[index][1])
        }
        return result
    }
}

@main enum DailyLoopPolicyChecks {
    static func main() throws {
        let input = try JSONDecoder().decode(FixtureFile.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        precondition(input.beats == DailyLoopPolicy.Beat.allCases.map(\.rawValue), "Source beat catalogue changed")
        precondition(input.androidSourceSHA256.count == 64 && input.cases.count == 1600)
        for fixture in input.cases {
            let context = fixture.context(), actual = DailyLoopPolicy.plan(context)
            let expected = fixture.expected.map { DailyLoopPolicy.Item(beat: DailyLoopPolicy.Beat(rawValue: $0.beat)!, minuteOfDay: $0.minute) }
            precondition(actual == expected, "Android/native plan mismatch at fixture \(fixture.id): \(actual) != \(expected)")
            precondition(actual == DailyLoopPolicy.plan(context), "Plan was not deterministic")
            let budget = DailyLoopPolicy.budget(frequency: context.frequency, daysAway: context.daysAway, dayOfYear: context.day.dayOfYear)
            precondition(actual.count <= budget && actual.count <= 3)
            if context.preferredEvening == 1080 {
                precondition(actual.filter { $0.minuteOfDay < 720 }.count <= 1)
            }
            precondition(Set(actual.map(\.beat)).count == actual.count)
            precondition(actual.allSatisfy { context.eligible.contains($0.beat) && (0..<1440).contains($0.minuteOfDay) })
            for (left, right) in zip(actual, actual.dropFirst()) { precondition(right.minuteOfDay - left.minuteOfDay >= 90) }
        }
        precondition(DailyLoopPolicy.Day(year: 2026, month: 2, day: 29) == nil)
        precondition(DailyLoopPolicy.Day(year: 2024, month: 2, day: 29)?.dayOfYear == 60)
        precondition(DailyLoopPolicy.Day(year: 2026, month: 13, day: 1) == nil)
        var plain = DailyLoopPolicy.Context(day: DailyLoopPolicy.Day(year: 2026, month: 11, day: 9)!, firstName: "Asha")
        precondition(DailyLoopPolicy.plan(plain).count == 2, "A third note needs a real reason")
        var custom = plain
        custom.morningFollowsRoutine = false
        custom.eveningFollowsRoutine = false
        custom.preferredEvening = 21 * 60
        precondition(DailyLoopPolicy.plan(custom).map(\.minuteOfDay) == [8 * 60, 21 * 60])
        plain.recentJournal = true
        precondition(DailyLoopPolicy.plan(plain).count == 3 && DailyLoopPolicy.plan(plain).last?.beat == .journal)
        plain.recentJournal = false; plain.streak = 3
        precondition(DailyLoopPolicy.plan(plain).count == 3)
        plain.streak = 0; plain.hasPerson = true; plain.hasOpenQuestion = true
        precondition(DailyLoopPolicy.plan(plain).count == 3)
        plain.daysAway = 3
        precondition(DailyLoopPolicy.plan(plain).count == 1 && DailyLoopPolicy.plan(plain).first?.beat == .winBack)
        plain.frequency = .off
        precondition(DailyLoopPolicy.plan(plain).isEmpty)
        var random = JavaLoopRandom(seed: 1)
        precondition((0..<100).allSatisfy { _ in random.sample(sent: -100, opened: 100).isFinite })
        print("DailyLoop policy passed 1,600 current Android/JVM differential fixtures, deterministic timing/budgets, genuine-third-note rules and invalid-input checks. No notifications scheduled.")
    }
}
