import Foundation

private struct ReviewCase: Decodable { let state: ReviewBudget; let now: Int64; let trigger: String; let version: String; let setbackAt: Int64; let decision: ReviewDecision }
private struct ReadingCase: Decodable { let state: CompletedReadings; let day: String; let requestID: String; let moment: ReadingMoment? }
@MainActor private final class FixtureRules: EngagementRules {
    let reviews: [ReviewCase]
    let readings: [ReadingCase]
    var reviewCalls = 0
    var readingCalls = 0
    init(_ directory: URL) throws {
        reviews = try JSONDecoder().decode([ReviewCase].self, from: Data(contentsOf: directory.appendingPathComponent("review.json")))
        readings = try JSONDecoder().decode([ReadingCase].self, from: Data(contentsOf: directory.appendingPathComponent("readings.json")))
    }
    func review(_ state: ReviewBudget, now: Int64, trigger: String, version: String, setbackAt: Int64) -> ReviewDecision? {
        reviewCalls += 1
        return reviews.first { $0.state == state && $0.now == now && $0.trigger == trigger && $0.version == version && $0.setbackAt == setbackAt }?.decision
    }
    func completed(_ state: CompletedReadings, day: String, requestID: String) -> ReadingMoment? {
        readingCalls += 1
        return readings.first { $0.state == state && $0.day == day && $0.requestID == requestID }?.moment
    }
}

@main enum EngagementChecks {
    @MainActor static func main() throws {
        let rules = try FixtureRules(URL(fileURLWithPath: CommandLine.arguments[1]))
        let isolatedSuite = "orbitara.engagement.fixture.\(UUID())"
        let isolated = UserDefaults(suiteName: isolatedSuite)!
        defer { isolated.removePersistentDomain(forName: isolatedSuite) }
        var uid = "reader-A", real = true, now: Int64 = 1_790_000_000_000, day = "2026-10-25"
        var version = ""
        func make() -> EngagementStore { EngagementStore(defaults: isolated, rules: rules, account: { uid }, signedIn: { real }, now: { now }, day: { day }, version: { version }) }
        func persist<T: Encodable>(_ value: T, key: String) { isolated.set(try! JSONEncoder().encode(value), forKey: key) }
        func read<T: Decodable>(_ key: String, _ type: T.Type) -> T? { isolated.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) } }

        _ = make()
        precondition(read("orbitara.review.budget", ReviewBudget.self) == ReviewBudget(firstSeen: now), "First launch establishes the conservative age floor")
        for fixture in rules.reviews {
            persist(fixture.state, key: "orbitara.review.budget"); now = fixture.now
            version = fixture.version
            let store = make()
            store.setbackAt = fixture.setbackAt
            precondition(store.claimReview(owner: uid, trigger: fixture.trigger) == fixture.decision.request)
            precondition(read("orbitara.review.budget", ReviewBudget.self) == fixture.decision.state, "Budget is durable before a platform request")
        }
        let reviewCalls = rules.reviewCalls
        precondition(!make().claimReview(owner: "reader-B", trigger: "practice_done") && reviewCalls == rules.reviewCalls)
        for fixture in rules.readings {
            day = fixture.day
            persist(fixture.state, key: "orbitara.ask.completed.\(uid)")
            let result = make().recordReading(owner: uid, requestID: fixture.requestID)
            precondition(result?.state == fixture.moment?.state && result?.invite == fixture.moment?.invite && result?.line == fixture.moment?.line)
            precondition(read("orbitara.ask.completed.\(uid)", CompletedReadings.self) == (fixture.moment?.state ?? fixture.state))
        }
        let recorded = rules.readingCalls
        real = false; precondition(make().recordReading(owner: uid, requestID: "unused") == nil)
        real = true; precondition(make().recordReading(owner: "reader-B", requestID: "unused") == nil)
        precondition(recorded == rules.readingCalls)
        persist(CompletedReadings(day: day, count: 9), key: "orbitara.ask.completed.reader-B")
        let review = isolated.data(forKey: "orbitara.review.budget")
        make().clearAccount(uid: uid); uid = "reader-B"
        precondition(isolated.data(forKey: "orbitara.ask.completed.reader-A") == nil)
        precondition(read("orbitara.ask.completed.reader-B", CompletedReadings.self)?.count == 9)
        precondition(isolated.data(forKey: "orbitara.review.budget") == review, "Sign-out must not reset the installation review budget")

        var saved: Set<String> = [], writes = 0, fails = true
        let practice = DailyPracticeRecorder(account: { uid }, today: { day }, contains: { saved.contains($0) }, write: { id, _ in
            if fails { throw CocoaError(.fileWriteUnknown) }
            writes += 1; saved.insert(id)
        })
        do { _ = try practice.markDone(owner: uid, day: day, text: "Take a walk"); preconditionFailure("Failed write reported done") }
        catch { precondition(!practice.isDone(owner: uid, day: day) && writes == 0) }
        fails = false
        let completed = try practice.markDone(owner: uid, day: day, text: "Take a walk")
        precondition(completed)
        precondition(practice.isDone(owner: uid, day: day) && writes == 1)
        let duplicate = try practice.markDone(owner: uid, day: day, text: "Different sign's task")
        let stale = try practice.markDone(owner: "reader-A", day: day, text: "Stale profile")
        precondition(!duplicate && !stale)
        day = "2026-10-27"; precondition(!practice.isDone(owner: uid, day: day))
        let staleDay = try practice.markDone(owner: uid, day: "2026-10-26", text: "Yesterday's reading")
        precondition(!staleDay && writes == 1)
        let empty = try practice.markDone(owner: uid, day: day, text: "  ")
        precondition(!empty)

        let listing = ReviewListing.url("https://apps.apple.com/in/app/orbitara/id123456789?old=1#fragment")!
        precondition(listing.absoluteString == "https://apps.apple.com/in/app/orbitara/id123456789?action=write-review")
        for bad in [nil, "", "$(APP_STORE_URL)", "https://apps.apple.com.evil.test/app/id123", "http://apps.apple.com/app/id123", "https://user:pass@apps.apple.com/app/id123", "https://apps.apple.com:444/app/id123", "https://apps.apple.com/app/id", "https://apps.apple.com/app/idYOUR_ID"] {
            precondition(ReviewListing.url(bad) == nil)
        }
        print("Engagement checks passed: real shared decision fixtures, durable review budget, reading milestones/deduplication, account isolation/cleanup, journal-write receipts and explicit App Store links. No store, review UI, production journal or share operation was used.")
    }
}
