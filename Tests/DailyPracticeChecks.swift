import Foundation

private struct PracticeCase: Decodable { let request: PracticeRequest; let selection: PracticeSelection }
@MainActor private final class PracticeHarness: DailyPracticeRules {
    let cases: [PracticeCase]
    var requests: [PracticeRequest] = []
    var onChoose: (() -> Void)?
    var fallback: ((PracticeRequest) -> PracticeSelection?)?
    init(_ url: URL) throws { cases = try JSONDecoder().decode([PracticeCase].self, from: Data(contentsOf: url)) }
    func choose(_ request: PracticeRequest) -> PracticeSelection? {
        requests.append(request)
        let result = cases.first { $0.request == request }?.selection ?? fallback?(request)
        onChoose?()
        return result
    }
}

@main enum DailyPracticeChecks {
    @MainActor static func main() throws {
        let h = try PracticeHarness(URL(fileURLWithPath: CommandLine.arguments[1]))
        let isolatedSuite = "orbitara.practice.fixture.\(UUID())"
        let storage = UserDefaults(suiteName: isolatedSuite)!
        defer { storage.removePersistentDomain(forName: isolatedSuite) }
        var uid = "reader-A", today = "2026-10-26"
        func make() -> DailyPracticeStore { DailyPracticeStore(defaults: storage, account: { uid }, today: { today }, rules: h) }
        for fixture in h.cases {
            today = fixture.request.day
            let line = make().line(owner: uid, day: today, birthYear: fixture.request.birthYear, focus: fixture.request.focus, inIndia: fixture.request.inIndia)
            precondition(line == fixture.selection.text)
            let saved = try JSONDecoder().decode([String: String].self, from: storage.data(forKey: "orbitara.practice.days.\(uid)")!)
            precondition(saved == fixture.selection.history, "Relaunch must retain the same authored-line history")
        }
        let count = h.requests.count
        precondition(make().line(owner: "stale-reader", day: today, birthYear: nil, focus: "", inIndia: false) == nil)
        precondition(make().line(owner: uid, day: "2026-10-25", birthYear: nil, focus: "", inIndia: false) == nil)
        precondition(h.requests.count == count, "Stale account/day actions must stop before selecting/persisting")
        let other = [today: h.cases[0].selection.text]
        storage.set(try JSONEncoder().encode(other), forKey: "orbitara.practice.days.reader-B")
        make().clearAccount(uid: "reader-A")
        precondition(storage.data(forKey: "orbitara.practice.days.reader-A") == nil)
        let preserved = try JSONDecoder().decode([String: String].self, from: storage.data(forKey: "orbitara.practice.days.reader-B")!)
        precondition(preserved == other)

        today = "2026-10-26"
        h.fallback = { request in PracticeSelection(day: request.day, text: h.cases[0].selection.text, history: request.history.merging([request.day: h.cases[0].selection.text]) { _, new in new }) }
        uid = "local"
        let localFirst = make().line(owner: uid, day: today, birthYear: nil, focus: "", inIndia: false)
        let identity = h.requests.last!.identity
        precondition(localFirst != nil && identity != "local" && UUID(uuidString: identity) != nil)
        _ = make().line(owner: uid, day: today, birthYear: nil, focus: "new focus", inIndia: true)
        precondition(h.requests.last!.identity == identity && h.requests.last!.history[today] == localFirst, "Signed-out identity/history stays stable without leaking another UID's lines")
        uid = "reader-A"
        h.onChoose = { uid = "reader-B" }
        precondition(make().line(owner: "reader-A", day: today, birthYear: nil, focus: "unmatched", inIndia: false) == nil)
        precondition(storage.data(forKey: "orbitara.practice.days.reader-A") == nil, "A reentrant account change cannot persist an old choice")
        h.onChoose = nil; uid = "reader-A"
        h.fallback = { request in PracticeSelection(day: "wrong-day", text: "bad", history: [request.day: "bad"]) }
        precondition(make().line(owner: uid, day: today, birthYear: nil, focus: "unmatched", inIndia: false) == nil)
        precondition(storage.data(forKey: "orbitara.practice.days.reader-A") == nil)

        var entries: Set<String> = [], writes = 0, fails = true
        let recorder = DailyPracticeRecorder(account: { uid }, today: { today }, contains: { entries.contains($0) }, write: { id, _ in
            if fails { throw CocoaError(.fileWriteUnknown) }; writes += 1; entries.insert(id)
        })
        do { _ = try recorder.markDone(owner: uid, day: today, kind: .practice, text: "Selected practice"); preconditionFailure("Failure reported done") }
        catch { precondition(!recorder.isDone(owner: uid, day: today, kind: .practice)) }
        fails = false
        let reading = try recorder.markDone(owner: uid, day: today, kind: .reading, text: "Reading's task")
        precondition(reading && !recorder.isDone(owner: uid, day: today, kind: .practice))
        let practice = try recorder.markDone(owner: uid, day: today, kind: .practice, text: "Selected practice")
        precondition(practice && writes == 2 && recorder.isDone(owner: uid, day: today, kind: .reading))
        let duplicate = try recorder.markDone(owner: uid, day: today, kind: .practice, text: "Selected practice")
        precondition(!duplicate && writes == 2)
        let old = today; today = "2026-10-27"
        let staleDay = try recorder.markDone(owner: uid, day: old, kind: .practice, text: "Old task")
        precondition(!staleDay && !recorder.isDone(owner: uid, day: today, kind: .practice))
        uid = "reader-B"
        let staleOwner = try recorder.markDone(owner: "reader-A", day: today, kind: .practice, text: "Old account")
        precondition(!staleOwner && writes == 2)
        print("Daily practice checks passed: real shared selection fixtures, durable local/UID history, unchanged day choices, invalid plans, account/day races, deletion isolation and independent successful journal receipts. No emulator, production journal or network operation was used.")
    }
}
