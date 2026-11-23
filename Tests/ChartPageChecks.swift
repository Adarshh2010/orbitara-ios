import Foundation

@MainActor final class ChartHarness {
    var uid = "reader-A"
    var held: [CheckedContinuation<ChartSnapshot?, Never>] = []
    func prepare(_ profile: UserProfile) async -> ChartSnapshot? { await withCheckedContinuation { held.append($0) } }
}

@main enum ChartPageChecks {
    static func expect(_ condition: Bool, _ message: String = "Chart check failed") { precondition(condition, message) }
    @MainActor static func wait(_ condition: () -> Bool) async {
        for _ in 0..<1000 { if condition() { return }; await Task.yield() }
        preconditionFailure("Chart task did not settle")
    }
    @MainActor static func main() async throws {
        let fixture = URL(fileURLWithPath: CommandLine.arguments[1])
        let bytes = try Data(contentsOf: fixture)
        let chart = try JSONDecoder().decode(ChartSnapshot.self, from: bytes)
        expect(chart.calculation?.origin == "local" && chart.calculation?.referenceFrame == "tropical")
        expect(chart.calculation?.calculatedAt != nil)
        let roundTrip = try JSONDecoder().decode(ChartSnapshot.self, from: JSONEncoder().encode(chart))
        expect(roundTrip.calculation == chart.calculation, "Caching must preserve the original calculation time")
        if var legacy = try JSONSerialization.jsonObject(with: bytes) as? [String: Any] {
            legacy.removeValue(forKey: "calculation")
            let decoded = try JSONDecoder().decode(ChartSnapshot.self, from: JSONSerialization.data(withJSONObject: legacy))
            expect(decoded.calculation == nil && decoded.planets == chart.planets)
        }
        expect(chart.hasHouses && chart.houses.count == 12 && chart.ascendant != nil)
        expect(chart.planets.allSatisfy { $0.house != nil && !$0.question.isEmpty })
        expect(chart.houses.flatMap(\.planets).sorted() == chart.planets.map(\.name).sorted())
        expect(chart.introduction.map(\.point) == ["Sun", "Moon", "Rising"])
        expect(chart.story?.chapters.count == 5 && (chart.story?.minutes ?? 0) > 0)
        let blocks = chart.story!.chapters.flatMap(\.blocks)
        expect(Set(blocks.map(\.type)).isSuperset(of: ["lead", "paragraph", "heading", "facts", "recognise", "sky", "pull"]))
        expect(blocks.filter { $0.type == "facts" }.allSatisfy { !$0.rows.isEmpty })
        expect(blocks.filter { $0.type == "recognise" }.allSatisfy { !$0.items.isEmpty })
        expect(chart.angles.allSatisfy { !$0.lead.isEmpty && $0.orb.isFinite })

        let harness = ChartHarness()
        let model = ChartPageModel(account: { harness.uid }, prepare: harness.prepare)
        var original = UserProfile(); original.name = "Priya"
        let first = Task { await model.load(original) }
        await wait { harness.held.count == 1 }
        expect(model.isLoading && model.snapshot == nil)
        harness.held[0].resume(returning: chart); await first.value
        expect(model.snapshot == chart && !model.isLoading && !model.failed && model.isCurrent)
        expect(model.current(for: original) == chart)
        var otherProfile = original; otherProfile.name = "Different reader"
        expect(model.current(for: otherProfile) == nil, "Old chart must hide before the edited profile's task begins")

        // Edits start a new generation. The old completion cannot remove its spinner/content.
        let old = Task { await model.load(original) }
        await wait { harness.held.count == 2 }
        var updated = original; updated.birthTime = "09:40"
        let current = Task { await model.load(updated) }
        await wait { harness.held.count == 3 }
        harness.held[1].resume(returning: chart); await old.value
        expect(model.snapshot == nil && model.isLoading)
        harness.held[2].resume(returning: chart); await current.value
        expect(model.snapshot == chart && !model.isLoading)

        let switched = Task { await model.load(original) }
        await wait { harness.held.count == 4 }
        harness.uid = "reader-B"
        expect(model.current(for: original) == nil)
        harness.held[3].resume(returning: chart); await switched.value
        expect(model.snapshot == nil && !model.isCurrent && !model.isLoading)

        let cancelled = Task { await model.load(original) }
        await wait { harness.held.count == 5 }
        cancelled.cancel(); harness.held[4].resume(returning: chart); await cancelled.value
        expect(model.snapshot == nil && !model.isLoading && !model.failed)
        let closed = Task { await model.load(original) }
        await wait { harness.held.count == 6 }
        model.cancel(); harness.held[5].resume(returning: chart); await closed.value
        expect(model.snapshot == nil && !model.isLoading && !model.failed)

        let failed = Task { await model.load(original) }
        await wait { harness.held.count == 7 }
        harness.held[6].resume(returning: nil); await failed.value
        expect(model.failed && !model.isLoading && model.snapshot == nil)
        expect(model.hasFailed(for: original) && !model.hasFailed(for: otherProfile))
        let retry = Task { await model.load(original) }
        await wait { harness.held.count == 8 }
        harness.held[7].resume(returning: chart); await retry.value
        expect(!model.failed && model.snapshot == chart)

        let suite = "orbitara.chart.check.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let introduction = ChartIntroductionStore(defaults: defaults)
        expect(!introduction.hasSeen)
        introduction.markSeen()
        expect(ChartIntroductionStore(defaults: defaults).hasSeen, "The first-open introduction preference survives relaunch")
        print("Chart checks passed: real shared JSON, all house/planet/story content, generation/account races, cancellation, retry and first-open persistence. No chart service, purchase or emulator was used.")
    }
}
