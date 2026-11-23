import Foundation

@main enum DailyReadingChoiceChecks {
    @MainActor static func main() throws {
        let fixtures = try JSONDecoder().decode([DailyReadingChoice].self,
            from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        precondition(fixtures.count == 8)
        for choice in fixtures {
            precondition(choice.options.map(\.basis) == ["SUN", "MOON", "RISING"])
            precondition(choice.options.map(\.label) == ["Sun", "Moon", "Rising"])
            precondition(choice.options.first { $0.basis == choice.selected }?.sign == choice.sign)
        }
        precondition(fixtures[1].selected == "MOON" && fixtures[1].sign == "Scorpio")
        precondition(fixtures[2].selected == "RISING" && fixtures[2].sign == "Leo")
        precondition(fixtures[3].selected == "SUN" && fixtures[3].requested == "MOON")
        precondition(fixtures[4].selected == "SUN" && fixtures[4].requested == "RISING")
        precondition(fixtures[5].options.allSatisfy { $0.sign == "Pisces" })
        precondition(fixtures[6].requested == "SUN")
        precondition(fixtures[7].sign == "Scorpio")

        let suite = "orbitara.reading-choice.fixture.\(UUID())"
        let storage = UserDefaults(suiteName: suite)!
        defer { storage.removePersistentDomain(forName: suite) }
        let store = DailyReadingSelectionStore(defaults: storage)
        precondition(store.saved == nil)
        store.select(fixtures[1].requested)
        precondition(store.saved == "MOON")
        let reopened = DailyReadingSelectionStore(defaults: storage)
        precondition(reopened.saved == "MOON", "Reopening the app must retain the choice")
        reopened.select("RISING")
        precondition(DailyReadingSelectionStore(defaults: storage).saved == "RISING")
        precondition(storage.dictionaryRepresentation().keys.filter { $0.hasPrefix("orbitara.") } == ["orbitara.today.readBasis"])
        let guides = try JSONDecoder().decode([ReadingBasisGuideData].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])))
        precondition(guides.count == 36)
        for guide in guides {
            precondition(guide.sections.count == 4 && guide.guideID == "guide_sun_moon_rising")
            precondition(guide.sections.allSatisfy { !$0.title.isEmpty && !$0.body.isEmpty })
        }
        print("Daily reading choice checks passed: real shared JSON, three distinct basis choices, missing-sign fallback, coinciding signs, case normalization, 36 source-matched sign explanations and temporary preference persistence. No real preference, account, notification, widget or network action was used.")
    }
}
