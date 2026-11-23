import Foundation

@main enum OrbaSessionChecks {
    @MainActor static func main() {
        var lease: ProfileSessionLease? = .init(owner: "reader-a", epoch: UUID())
        func make() -> OrbaSession { OrbaSession(session: lease!, currentSession: { lease }) }
        let model = make()
        expect(!model.begin(at: 0), "A closed/inactive or blank form must not begin")
        model.setForeground(true); model.thought = " \n\t"
        expect(!model.begin(at: 0), "Blank thought")
        let family = "👨‍👩‍👧‍👦"
        model.thought = String(repeating: family, count: 401)
        expect(model.thought == String(repeating: family, count: 400), "Thought limit broke a character")
        model.thought = "  A private thought.  "
        expect(!model.begin(at: .nan) && model.begin(at: 10), "Invalid clock or explicit begin")
        model.thought = "Changed after begin"
        expect(model.thought == "  A private thought.  " && !model.begin(at: 11), "A running thought must stay frozen")
        expect(model.takePrompt() == nil, "A thought left before explicit completion")
        model.tick(at: 10.05)
        expect(abs(model.elapsed - 0.05) < 0.00001, "Foreground frame time")
        model.tick(at: 100)
        expect(abs(model.elapsed - 0.15) < 0.00001, "A delayed frame skipped ahead")
        model.setForeground(false)
        let background = model.elapsed
        model.tick(at: 500)
        expect(model.elapsed == background, "Background time advanced")
        model.setForeground(true)
        model.tick(at: 500)
        model.tick(at: 500.05)
        expect(model.elapsed > background, "Foreground clock did not resume automatically")
        model.setForeground(false)
        let suspended = model.elapsed
        model.tick(at: 1000); model.setForeground(true); model.tick(at: 1500)
        expect(model.elapsed == suspended, "A background gap advanced the clock")
        model.tick(at: 1500.05)
        model.tick(at: .infinity); model.tick(at: .nan)
        expect(model.elapsed > suspended, "Invalid clock corrupted foreground progress")
        for index in 1...700 { model.tick(at: 1500 + Double(index) * 0.1) }
        expect(model.phase == .complete && model.elapsed == 60 && model.remainingSeconds == 0, "Session did not finish at the full minute")
        let prompt = model.takePrompt()
        expect(prompt == "Something has been on my mind:\n\nA private thought.\n\nHelp me think this through calmly. Keep it kind and plain. If my chart is relevant, use it briefly; if not, leave astrology out.", "Android Ask handoff copy")
        expect(model.phase == .closed && model.thought.isEmpty && model.takePrompt() == nil, "Handoff did not consume the thought once")

        let abandoned = make(); abandoned.setForeground(true); abandoned.thought = "Do not retain me"
        _ = abandoned.begin(at: 1); abandoned.close(); abandoned.tick(at: 2)
        expect(abandoned.thought.isEmpty && abandoned.phase == .closed && !abandoned.begin(at: 3), "Close could be undone")
        for stage in [OrbaSession.Phase.input, .breathing, .complete] {
            let stale = make(); stale.setForeground(true); stale.thought = "Original account only"
            if stage != .input { _ = stale.begin(at: 0) }
            if stage == .complete { for index in 1...700 { stale.tick(at: Double(index) * 0.1) } }
            let original = lease!
            lease = .init(owner: "reader-b", epoch: UUID())
            expect(stale.phase == .closed && stale.thought.isEmpty && stale.takePrompt() == nil, "Another account could read or hand off the private thought")
            stale.tick(at: 80)
            lease = .init(owner: original.owner, epoch: UUID())
            expect(stale.phase == .closed && !stale.begin(at: 81), "A/B/A revived an old session")
        }
        let unavailable = make(); unavailable.setForeground(true); unavailable.thought = "Recovery is not the original context"
        lease = nil
        expect(unavailable.phase == .closed && unavailable.thought.isEmpty, "Unavailable identity exposed the thought")
        print("Orba session checks passed: explicit start, 400 whole characters, frozen thought, frame-clock bounds, automatic foreground continuation, background suspension, complete minute, one-time Android draft handoff, close and account epochs. No pause controls; no audio or network operations.")
    }
    private static func expect(_ condition: Bool, _ message: String) { precondition(condition, message) }
}
