import Foundation
import OrbitaraCore

extension DailyLoopFactsProvider {
    /// Creates closures only; Firebase/profile lookups happen when prepare() captures identity.
    static func live() -> DailyLoopFactsProvider {
        DailyLoopFactsProvider(sources: Sources(identity: {
            guard let lease = DailyLoopRuntime.session, let profile = ProfileStore.shared.profile else { return nil }
            return Identity(owner: lease.owner, lease: lease, profile: profile,
                            basis: DailyReadingSelectionStore.shared.saved,
                            configuration: RemoteConfigStore.shared.revision, zoneID: TimeZone.current.identifier)
        }, chart: { profile in
            await ChartSnapshotBridge.prepare(ChartBirthInput(profile))
        }, sign: { identity, chart in
            let profile = identity.profile
            return DailyReadingChoiceBridge.resolve(saved: identity.basis,
                sun: SunSign.name(profile: profile), chart: chart)?.sign
        }, sunSign: { profile, chart in
            chart?.sun ?? SunSign.name(profile: profile)
        }, reading: { sign, day in
            guard let value = DailyHoroscopeService.cached(sign: sign, date: day) else { return nil }
            return Reading(day: day, sign: sign, headline: value.headline, color: value.luckyColor,
                           number: value.luckyNumber, general: value.isGeneralGuidance)
        }, local: { identity in
            guard ProfileStore.shared.isCurrent(identity.lease), AuthService.shared.accountKey == identity.owner else { return nil }
            var local = Local(owner: identity.owner)
            local.person = YourPersonStore.shared.current?.name
            local.streak = StreakStore.shared.current
            local.journalDates = JournalStore.shared.entries.map(\.date)
            if let history = DailyLoopRuntime.history(for: identity.lease) {
                local.lastOpen = history.lastOpen
                local.engagement = history.learning
                local.signalHistory = history
            }
            return local
        }, shared: { identity, chart, interval, selectedSign, now in
            DailyLoopSharedFacts.resolve(identity: identity, chart: chart, interval: interval,
                                         selectedSign: selectedSign, now: now)
        }, sky: { moment, interval in
            DailyLoopSharedFacts.sky(moment: moment, interval: interval)
        }))
    }
}

@MainActor private enum DailyLoopSharedFacts {
    static func resolve(identity: DailyLoopFactsProvider.Identity, chart: ChartSnapshot?, interval: DateInterval,
                        selectedSign: String, now: Date) -> DailyLoopFactsProvider.Shared {
        var value = DailyLoopFactsProvider.Shared()
        guard let zone = TimeZone(identifier: identity.zoneID) else { return value }
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        let parts = calendar.dateComponents([.year, .month, .day], from: interval.start)
        guard let y = parts.year, let m = parts.month, let d = parts.day,
              let day = DailyLoopPolicy.Day(year: y, month: m, day: d) else { return value }
        let date = Kotlinx_datetimeLocalDate(year: Int32(y), month: Int32(m), day: Int32(d))
        if let chart {
            for (point, core, sign) in [(DailyLoopContent.Point.sun, SignReadings.Point.sun, Optional(chart.sun)),
                                        (.moon, .moon, chart.moon), (.rising, .rising, chart.rising)] {
                guard let sign, let reading = SignReadings.shared.of(point: core, sign: sign) else { continue }
                value.stories.append(.init(point: point, sign: sign, inLife: reading.inLife))
            }
        }
        let lord = LuckyWhy.shared.lordOf(date: date)
        let id = day.sunday ? Readables.shared.signId(sign: selectedSign) ?? lord.readableId : lord.readableId
        if let page = Readables.shared.get(id: id) {
            value.read = .init(id: page.id, shortName: page.shortName, quote: page.quote?.text,
                               minutes: Int(page.minutes), planet: page.kind == .planet)
        }
        let goal = RecommendedQuestions.shared.categoryForGoal(goal: identity.profile.coreFocus)
        let fallback: [AskQuestionBank.Topic] = [.work, .selfTopic, .social]
        let topic = AskQuestionBank.shared.topicForTab(tab: goal.askTab) ?? fallback[day.dayOfYear % 3]
        let questions = AskedQuestions.shared.unasked(questions: AskQuestionBank.shared.questions(topic: topic, personName: nil))
        if !questions.isEmpty {
            let question = questions[Int(day.epochDay) % questions.count]
            if !DailyLoopContent.isSensitive(question) { value.curiosity = question }
        }
        let dayKey = DailyLoopFactsProvider.dateKey(interval.start, zone: zone)
        let rising = ReaderRising.sign(for: identity.profile)
        if let n = YourSkyBridge.shared.notice(risingSign: Int32(rising), isoDate: dayKey, zoneId: identity.zoneID) {
            value.notice = .init(planet: n.planet, house: SkyAhead.shared.ordinal(n: n.house), line: n.line, ask: n.ask)
        }
        let tomorrow = DailyLoopFactsProvider.dateKey(interval.end, zone: zone)
        for event in CosmicEventsRepository.shared.allEvents {
            let key: String
            if let millis = event.startEpochMs {
                key = DailyLoopFactsProvider.dateKey(Date(timeIntervalSince1970: millis.doubleValue / 1000), zone: zone)
            } else { key = event.date.description }
            let item = DailyLoopContent.Event(id: event.id, title: event.title, subtitle: event.subtitle, impact: event.impact)
            if key == dayKey, value.eventToday == nil { value.eventToday = item }
            if key == tomorrow, value.eventTomorrow == nil { value.eventTomorrow = item }
        }
        if dayKey == DailyHoroscopeService.dateKey(now, zone: zone) {
            value.practice = DailyPracticeStore.shared.line(owner: identity.owner, day: dayKey,
                birthYear: identity.profile.birthYear, focus: identity.profile.coreFocus, inIndia: DailyPracticeStore.inIndia)
        }
        if !RemoteConfigStore.shared.isEnabled("tarot") { value.enabled.remove(.card) }
        if !RemoteConfigStore.shared.isEnabled("compatibility") { value.enabled.remove(.match) }
        if StreakStore.shared.isOnVacation || StreakStore.shared.freezes > 0 { value.enabled.remove(.streak) }
        return value
    }
    static func sky(moment: Date, interval: DateInterval) -> DailyLoopFactsProvider.Sky {
        let engine = PlanetaryTransitEngine.shared
        func jd(_ date: Date) -> Double { engine.julianDay(epochMs: Int64(date.timeIntervalSince1970 * 1000)) }
        func moon(_ date: Date) -> String? {
            guard let longitude = engine.tropicalLongitudeOf(name: "Moon", jd: jd(date))?.doubleValue,
                  longitude.isFinite else { return nil }
            let normalized = (longitude.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
            return WesternSky.signs[Int(normalized / 30)]
        }
        let start = moon(interval.start), end = moon(interval.end.addingTimeInterval(-1))
        let changed = start != nil && end != nil && start != end
        return .init(moon: moon(moment), incomingMoon: changed ? end : nil, moonChanges: changed,
                     tension: SkyTension.shared.today(jd: jd(moment)))
    }
}
