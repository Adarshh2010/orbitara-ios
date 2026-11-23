import Foundation

@MainActor private final class FactHarness {
    var now = ISO8601DateFormatter().date(from: "2026-11-08T12:00:00Z")!
    var owner = "fixture-A", epoch = UUID(), basis: String? = "SUN", configuration = 1, zone = "UTC"
    var profile: UserProfile = {
        var p = UserProfile(); p.name = "Asha Reader"; p.birthYear = "1998"; p.birthMonth = 6; p.birthDay = 18; return p
    }()
    var holdChart = false, continuation: CheckedContinuation<ChartSnapshot?, Never>?
    var chartCalls = 0, skyCalls = 0, sharedCalls = 0
    var foreignLocal = false, generalReading = false, wrongReadingDay = false, wrongReadingSign = false
    var coherent = true
    var availableReading = true, readingNumber = 5, sunAvailable = true
    var lastOpen: Date?
    var dates: [Date] = []
    var stories: [DailyLoopContent.SignStory] = []
    var enabled = Set(DailyLoopPolicy.Beat.allCases)
    var identity: DailyLoopFactsProvider.Identity {
        .init(owner: owner, lease: .init(owner: owner, epoch: epoch), profile: profile, basis: basis,
              configuration: configuration, zoneID: zone)
    }
    func make() -> DailyLoopFactsProvider {
        DailyLoopFactsProvider(sources: .init(identity: { self.coherent ? self.identity : nil }, chart: { _ in
            self.chartCalls += 1
            if self.holdChart { self.holdChart = false; return await withCheckedContinuation { self.continuation = $0 } }
            return nil
        }, sign: { identity, _ in identity.basis == "MOON" ? "Pisces" : "Gemini" }, sunSign: { _, _ in "Gemini" }, reading: { sign, day in
            guard self.availableReading, self.sunAvailable || sign != "Gemini" else { return nil }
            return .init(day: self.wrongReadingDay ? "1900-01-01" : day, sign: self.wrongReadingSign ? "Aries" : sign,
                         headline: "Reading for \(sign)", color: sign == "Gemini" ? "amber" : "green",
                         number: sign == "Gemini" ? self.readingNumber : 8, general: self.generalReading)
        }, local: { identity in
            var local = DailyLoopFactsProvider.Local(owner: self.foreignLocal ? "fixture-B" : identity.owner)
            local.person = "Mira Person"; local.streak = 6; local.journalDates = self.dates; local.lastOpen = self.lastOpen
            local.openQuestion = "A PRIVATE_WORDS follow-up"; return local
        }, shared: { _, _, _, _, _ in
            self.sharedCalls += 1
            var value = DailyLoopFactsProvider.Shared(); value.practice = "A real practice for today"
            value.stories = self.stories; value.enabled = self.enabled; return value
        }, sky: { _, _ in
            self.skyCalls += 1
            return .init(moon: "Aries", incomingMoon: "Taurus", moonChanges: true, tension: "The Moon squares Saturn today.")
        }, clock: { self.now }))
    }
    func wait() async {
        for _ in 0..<1000 { if continuation != nil { return }; await Task.yield() }
        preconditionFailure("Chart suspension did not start")
    }
    func resume() { let old = continuation; continuation = nil; old?.resume(returning: nil) }
}
@main enum DailyLoopFactsChecks {
    @MainActor private static func expect(_ condition: Bool, _ message: String = "Fact check failed") {
        precondition(condition, message)
    }
    @MainActor static func main() async throws {
        let h = FactHarness(), provider = h.make()
        let snapshot = await provider.prepare(dayContaining: h.now, now: h.now)!
        let glance = snapshot.facts(for: .glance, at: h.now)!
        expect(glance.firstName == "Asha" && glance.person == "Mira" && snapshot.selectedSign == "Gemini")
        expect(glance.headline == "Reading for Gemini" && glance.luckyNumber == 5)
        h.basis = "MOON"
        let moonReading = await provider.prepare(dayContaining: h.now, now: h.now)?.facts(for: .lucky, at: h.now)
        expect(moonReading?.headline == "Reading for Pisces" && moonReading?.luckyColor == "amber" && moonReading?.luckyNumber == 5)
        h.sunAvailable = false
        let moonOnly = await provider.prepare(dayContaining: h.now, now: h.now)?.facts(for: .lucky, at: h.now)
        expect(moonOnly?.headline == "Reading for Pisces" && moonOnly?.luckyColor == nil && moonOnly?.luckyNumber == nil)
        h.sunAvailable = true
        h.basis = "SUN"
        expect(glance.practice == "A real practice for today" && glance.signStories.isEmpty,
                     "Missing chart must not invent Moon/Rising stories")
        expect(glance.moonSign == "Aries" && snapshot.facts(for: .sky, at: h.now)?.moonSign == "Taurus",
                     "Ingress must name the incoming sign, other notes the display-time Moon")
        expect(snapshot.facts(for: .glance, at: snapshot.interval.end) == nil)
        expect(snapshot.facts(for: .glance, at: snapshot.interval.start.addingTimeInterval(-1)) == nil)
        let prior = h.skyCalls
        _ = snapshot.context(frequency: .all)
        expect(h.skyCalls == prior + 1, "Context recomputed astronomy separately for every beat")
        let tomorrow = h.now.addingTimeInterval(86_400)
        let future = await provider.prepare(dayContaining: tomorrow, now: h.now)!
        expect(future.facts(for: .practice, at: tomorrow)?.practice == nil, "Today's practice leaked into tomorrow")
        h.availableReading = false
        expect(await provider.prepare(dayContaining: tomorrow, now: h.now)?.facts(for: .glance, at: tomorrow)?.headline == nil)
        h.availableReading = true
        for mode in 0..<3 {
            h.generalReading = mode == 0; h.wrongReadingDay = mode == 1; h.wrongReadingSign = mode == 2
            let bad = await provider.prepare(dayContaining: h.now, now: h.now)!
            let facts = bad.facts(for: .glance, at: h.now)!
            expect(facts.headline == nil && facts.luckyColor == nil && facts.luckyNumber == nil, "Unconfirmed reading was used")
        }
        h.generalReading = false; h.wrongReadingDay = false; h.wrongReadingSign = false; h.readingNumber = 10
        expect(await provider.prepare(dayContaining: h.now, now: h.now)?.facts(for: .lucky, at: h.now)?.luckyNumber == nil)
        h.foreignLocal = true
        expect(await provider.prepare(dayContaining: h.now, now: h.now) == nil)
        h.foreignLocal = false
        for change in 0..<7 {
            let sharedBefore = h.sharedCalls
            h.holdChart = true
            let task = Task { await provider.prepare(dayContaining: h.now, now: h.now) }
            await h.wait()
            switch change {
            case 0: h.owner = "fixture-B"; h.epoch = UUID()
            case 1: h.epoch = UUID() // Same account returning after an intervening session.
            case 2: h.basis = h.basis == "SUN" ? "MOON" : "SUN"
            case 3: h.profile.name = "A different reader"
            case 4: h.configuration += 1
            case 5: h.zone = h.zone == "UTC" ? "America/New_York" : "UTC"
            default: h.coherent = false
            }
            h.resume(); expect(await task.value == nil, "Stale chart result crossed its captured context")
            expect(h.sharedCalls == sharedBefore, "Stale work reached later private/shared adapters")
            h.coherent = true
        }
        h.holdChart = true
        let cancelled = Task { await provider.prepare(dayContaining: h.now, now: h.now) }
        await h.wait(); cancelled.cancel(); h.resume()
        expect(await cancelled.value == nil)
        let fresh = await provider.prepare(dayContaining: h.now, now: h.now)!
        h.basis = "RISING"
        expect(!fresh.isCurrent && fresh.context(frequency: .all) == nil && fresh.candidates(for: .glance, at: h.now).isEmpty)
        let timed = await provider.prepare(dayContaining: h.now, now: h.now)!
        h.now = h.now.addingTimeInterval(86_400)
        expect(!timed.isCurrent, "Snapshot survived a local day change")
        h.profile.birthMonth = 2; h.profile.birthDay = 31
        let calls = h.chartCalls
        expect(await provider.prepare(dayContaining: h.now, now: h.now) == nil && h.chartCalls == calls)
        h.profile.birthMonth = 6; h.profile.birthDay = 18
        expect(await provider.prepare(dayContaining: h.now.addingTimeInterval(-86_400), now: h.now) == nil)
        expect(await provider.prepare(dayContaining: h.now.addingTimeInterval(8 * 86_400), now: h.now) == nil)
        for (date, hours) in [("2026-03-08T12:00:00Z", 23.0), ("2026-11-01T12:00:00Z", 25.0)] {
            h.now = ISO8601DateFormatter().date(from: date)!; h.zone = "America/New_York"
            let day = await provider.prepare(dayContaining: h.now, now: h.now)!
            expect(day.interval.duration == hours * 3600, "DST day was treated as a fixed 24 hours")
        }
        h.zone = "UTC"; h.now = ISO8601DateFormatter().date(from: "2026-11-08T12:00:00Z")!
        h.lastOpen = h.now; h.dates = [h.now.addingTimeInterval(-6 * 86_400), h.now.addingTimeInterval(86_400)]
        let close = await provider.prepare(dayContaining: h.now, now: h.now)!
        expect(close.context(frequency: .all)?.recentJournal == true)
        let distant = await provider.prepare(dayContaining: h.now.addingTimeInterval(6 * 86_400), now: h.now)!
        expect(distant.context(frequency: .all)?.recentJournal == false, "A future-dated journal or expired habit justified a future third note")
        expect(distant.context(frequency: .all)?.daysAway ?? 0 >= 6)
        for invalid in [Double.nan, Double.infinity, -1e300] {
            h.lastOpen = Date(timeIntervalSince1970: invalid)
            let safe = await provider.prepare(dayContaining: h.now, now: h.now)!
            expect(safe.context(frequency: .all)?.daysAway == 0)
        }
        let finite = await provider.prepare(dayContaining: h.now, now: h.now)!
        let validClock = h.now
        h.now = Date(timeIntervalSince1970: .infinity)
        expect(!finite.isCurrent)
        h.now = validClock
        var temporary: DailyLoopFactsProvider? = h.make()
        let independent = await temporary!.prepare(dayContaining: h.now, now: h.now)!
        temporary = nil
        expect(independent.isCurrent, "Snapshot depended on its builder staying alive")
        h.now = validClock.addingTimeInterval(-1)
        expect(!independent.isCurrent, "Clock reversal did not invalidate captured facts")
        h.now = validClock
        let json = Data(#"{"headline":"Fallback","text":"General words","isGeneralGuidance":true}"#.utf8)
        let fallback = try JSONDecoder().decode(DailyReading.self, from: json)
        expect(fallback.isGeneralGuidance && !fallback.isPublished)
        let old = try JSONDecoder().decode(DailyReading.self, from: Data(#"{"headline":"Old cached reading","text":"Words"}"#.utf8))
        expect(old.isPublished && old.headline == "Old cached reading")
        let blank = try JSONDecoder().decode(DailyReading.self, from: Data(#"{"text":"  \n"}"#.utf8))
        expect(!blank.isPublished)
        let fixture = "test-\(UUID().uuidString.lowercased())"
        let cacheKey = "orbitara.daily.\(fixture).2026-11-10"
        defer { UserDefaults.standard.removeObject(forKey: cacheKey) }
        let local = DailyReading(guidanceHeadline: "On-device reading", text: "Follow the Moon.", why: "", todo: "")
        expect(!local.isPublished && local.scores.isEmpty && local.luckyNumber == 0)
        UserDefaults.standard.set(try JSONEncoder().encode(local), forKey: cacheKey)
        expect(DailyHoroscopeService.cached(sign: fixture, date: "2026-11-10") == nil)
        UserDefaults.standard.set(try JSONEncoder().encode(old), forKey: cacheKey)
        expect(DailyHoroscopeService.cached(sign: fixture, date: "2026-11-10") == old)
        let leaked = Data(#"{"headline":"A headline","text":"Covering 6 aspects in 10 sentences."}"#.utf8)
        UserDefaults.standard.set(leaked, forKey: cacheKey)
        expect(DailyHoroscopeService.cached(sign: fixture, date: "2026-11-10") == nil)
        let metadata = Data(#"{"headline":"Reply with strictly 150 words","text":"Keep the actual reading.","embrace":["Tea","Reply with strictly"],"todo":"{\"text\":\"prompt\"}","luckyColor":"Ochre"}"#.utf8)
        UserDefaults.standard.set(metadata, forKey: cacheKey)
        let clean = DailyHoroscopeService.cached(sign: fixture, date: "2026-11-10")
        expect(clean?.text == "Keep the actual reading." && clean?.headline == "" && clean?.todo == "")
        expect(clean?.embrace == ["Tea"] && clean?.luckyColor == "Ochre")
        print("DailyLoop owned facts passed: session/profile/basis/config races, cancellation, cache/date/sign/fallback guards, exact Moon targets, future practice/journal rules, expiry and 23/25-hour DST days. Injected sources only.")
    }
}
