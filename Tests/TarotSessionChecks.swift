import Foundation

private struct RestoreCase: Decodable { let savedDay: String?, savedId: String?, today: String, expected: String? }
private struct TarotFixtures: Decodable { let ids: [String]; let restores: [RestoreCase] }
@MainActor private final class TarotHarness {
    let fixtures: TarotFixtures
    var uid = "reader-A", day = "2026-10-26", pro = false
    var records: [String: TarotDailyRecord] = [:]
    var queued: [[String]] = []
    var counts: [Int] = []
    var writes: [String] = []
    var failWrite = false
    var moon = "Pisces"
    var onDraw: (() -> Void)?
    var onRead: (() -> Void)?
    init(_ fixtures: TarotFixtures) { self.fixtures = fixtures }
    func read(_ uid: String) -> TarotDailyRecord? {
        let result = records[uid], action = onRead; onRead = nil; action?(); return result
    }
    func draw(_ count: Int) -> [String] {
        counts.append(count); let action = onDraw; onDraw = nil; action?()
        return queued.isEmpty ? [] : queued.removeFirst()
    }
    func make() -> TarotSessionModel {
        TarotSessionModel(account: { self.uid }, today: { self.day }, pro: { self.pro }, catalog: Set(fixtures.ids), read: { uid, _ in self.read(uid) },
            write: { uid, record in
                precondition(uid == self.uid)
                if self.failWrite { throw CocoaError(.fileWriteUnknown) }
                self.records[uid] = record; self.writes.append(uid)
            }, restore: { record, day in
                self.fixtures.restores.first { $0.savedDay == record?.day && $0.savedId == record?.cardID && $0.today == day }?.expected
            }, draw: draw, moonSign: { self.moon })
    }
}
@main enum TarotSessionChecks {
    @MainActor static func main() throws {
        let fixture = try JSONDecoder().decode(TarotFixtures.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        let isolatedSuite = "orbitara.tarot.fixture.\(UUID())"
        let isolated = UserDefaults(suiteName: isolatedSuite)!
        defer { isolated.removePersistentDomain(forName: isolatedSuite) }
        isolated.set("2026-10-26", forKey: "orbitara.tarot.lastDailyDate"); isolated.set(fixture.ids[0], forKey: "orbitara.tarot.lastDailyId")
        let cache = TarotDailyStore(defaults: isolated)
        precondition(isolated.string(forKey: "orbitara.tarot.lastDailyId") == nil, "An ownerless legacy record cannot belong to the next reader")
        try cache.save(uid: "A", record: .init(day: "2026-10-26", cardID: fixture.ids[0]))
        try cache.save(uid: "B", record: .init(day: "2026-10-26", cardID: fixture.ids[1]))
        try cache.save(uid: "A", record: .init(day: "2026-10-27", cardID: fixture.ids[1]))
        isolated.set(try JSONEncoder().encode(TarotDailyRecord(day: "2026-10-26", cardID: fixture.ids[0])),
                     forKey: "orbitara.tarot.daily.legacy")
        let relaunched = TarotDailyStore(defaults: isolated)
        precondition(relaunched.load(uid: "A", day: "2026-10-26")?.cardID == fixture.ids[0])
        precondition(relaunched.load(uid: "A", day: "2026-10-27")?.cardID == fixture.ids[1])
        precondition(relaunched.load(uid: "legacy", day: "2026-10-26")?.cardID == fixture.ids[0])
        relaunched.clear(uid: "A")
        precondition(relaunched.load(uid: "A", day: "2026-10-26") == nil && relaunched.load(uid: "A", day: "2026-10-27") == nil)
        precondition(relaunched.load(uid: "B", day: "2026-10-26")?.cardID == fixture.ids[1])

        let h = TarotHarness(fixture), model = h.make(); model.refresh()
        precondition(model.isCurrent && !model.hasDaily)
        h.queued = [[fixture.ids[0]]]
        precondition(model.drawDaily() == .drawn && model.dailyID == fixture.ids[0] && h.writes == [h.uid])
        precondition(model.drawDaily() == .drawn && h.counts == [1] && h.writes.count == 1, "A repeated tap/reopen restores the original card")
        model.refresh(); precondition(model.dailyID == fixture.ids[0])
        model.draft = "Private question"
        precondition(model.drawSpread(withoutQuestion: true) == .requiresPro && model.draft == "Private question" && h.counts == [1])
        h.pro = true; h.queued = [Array(fixture.ids.prefix(3))]
        precondition(model.drawSpread() == .drawn && model.spreadQuestion == "Private question" && model.canReadSpread)
        h.moon = "Aries"
        precondition(model.spreadMoonSign == "Pisces")
        model.draft = "An edited draft"
        precondition(model.spreadQuestion == "Private question", "Editing a draft cannot rewrite the reading's original question")
        h.pro = false; precondition(!model.canReadSpread); model.enforceAccess()
        precondition(model.spreadIDs.isEmpty && model.spreadQuestion == nil && model.spreadMoonSign == nil && model.draft == "An edited draft")
        h.pro = true; h.queued = [Array(fixture.ids.suffix(3))]
        precondition(model.drawSpread(withoutQuestion: true) == .drawn && model.spreadQuestion == nil && model.draft.isEmpty && h.writes.count == 1)

        h.day = "2026-10-27"
        let beforeMidnight = h.counts.count
        precondition(!model.hasDaily && model.drawDaily() == .stale && h.counts.count == beforeMidnight)
        h.queued = [[fixture.ids[1]]]; precondition(model.drawDaily() == .drawn && h.records[h.uid]?.day == h.day)
        model.draft = "Reader A's private words"; h.uid = "reader-B"
        precondition(!model.isCurrent && !model.hasDaily && !model.canReadSpread)
        model.refresh(); precondition(model.draft.isEmpty && model.spreadQuestion == nil && model.spreadIDs.isEmpty && model.dailyID == nil)

        let failure = TarotHarness(fixture), failedModel = failure.make(); failedModel.refresh()
        failure.failWrite = true; failure.queued = [[fixture.ids[0]]]
        precondition(failedModel.drawDaily() == .failed && failedModel.dailyID == nil && failure.records.isEmpty)
        failure.failWrite = false; failure.queued = [[fixture.ids[1]]]
        precondition(failedModel.drawDaily() == .drawn && failedModel.message == nil)
        failure.pro = true
        for bad in [[], [fixture.ids[0]], [fixture.ids[0], fixture.ids[0], fixture.ids[1]], ["bad", fixture.ids[1], fixture.ids[2]]] {
            failure.queued = [bad]; precondition(failedModel.drawSpread() == .failed && failedModel.spreadIDs.isEmpty)
        }
        failure.queued = [Array(fixture.ids.prefix(3))]; failure.onDraw = { failure.pro = false }
        precondition(failedModel.drawSpread() == .stale && failedModel.spreadIDs.isEmpty)

        let race = TarotHarness(fixture), racing = race.make(); racing.refresh()
        race.queued = [[fixture.ids[0]]]; race.onDraw = { race.uid = "reader-B"; racing.refresh() }
        precondition(racing.drawDaily() == .stale && race.writes.isEmpty && racing.dailyID == nil)
        race.uid = "reader-A"; racing.refresh(); race.records[race.uid] = .init(day: race.day, cardID: fixture.ids[0])
        race.onRead = { race.uid = "reader-B"; racing.refresh() }
        precondition(racing.drawDaily() == .stale && !racing.hasDaily && race.writes.isEmpty)
        print("Tarot session checks passed: real shared restore fixtures, per-UID persistence/cleanup, same-day reuse, midnight, frozen questions, Pro/revocation gates, write retry, malformed draws and account races. No emulator, purchase, network or production account operation was used.")
    }
}
