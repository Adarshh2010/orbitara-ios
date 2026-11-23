import Foundation
import Observation

@MainActor @Observable final class TarotSessionModel {
    enum DrawOutcome: Equatable { case drawn, requiresPro, failed, stale }
    private(set) var owner = ""
    private(set) var day = ""
    private(set) var dailyID: String?
    private(set) var spreadIDs: [String] = []
    private(set) var spreadQuestion: String?
    private(set) var spreadMoonSign: String?
    private(set) var message: String?
    var draft = ""
    private var generation = UUID()
    private let account: () -> String
    private let today: () -> String
    private let pro: () -> Bool
    private let catalog: Set<String>
    private let read: (String, String) -> TarotDailyRecord?
    private let write: (String, TarotDailyRecord) throws -> Void
    private let restore: (TarotDailyRecord?, String) -> String?
    private let draw: (Int) -> [String]
    private let moonSign: () -> String?

    init(account: @escaping () -> String, today: @escaping () -> String, pro: @escaping () -> Bool, catalog: Set<String>,
         read: @escaping (String, String) -> TarotDailyRecord?, write: @escaping (String, TarotDailyRecord) throws -> Void,
         restore: @escaping (TarotDailyRecord?, String) -> String?, draw: @escaping (Int) -> [String],
         moonSign: @escaping () -> String? = { nil }) {
        self.account = account; self.today = today; self.pro = pro; self.catalog = catalog
        self.read = read; self.write = write; self.restore = restore; self.draw = draw
        self.moonSign = moonSign
    }
    var isCurrent: Bool { owner == account() && day == today() }
    var canReadSpread: Bool { isCurrent && pro() && spreadIDs.count == 3 }
    var hasDaily: Bool { isCurrent && dailyID != nil }
    func refresh() {
        let uid = account(), date = today()
        if uid != owner {
            generation = UUID(); owner = uid; day = date; dailyID = nil
            spreadIDs = []; spreadQuestion = nil; spreadMoonSign = nil; draft = ""; message = nil
        } else if date != day { generation = UUID(); day = date; dailyID = nil; message = nil }
        let epoch = generation, record = read(uid, date)
        let id = restore(record, date)
        guard epoch == generation, uid == account(), date == today() else { return }
        dailyID = id.flatMap { catalog.contains($0) ? $0 : nil }
        enforceAccess()
    }
    func enforceAccess() {
        guard !pro() else { return }
        spreadIDs = []; spreadQuestion = nil; spreadMoonSign = nil
    }
    func drawDaily() -> DrawOutcome {
        guard isCurrent else { refresh(); return .stale }
        let uid = owner, date = day, epoch = generation
        let restored = restore(read(uid, date), date)
        guard valid(epoch, uid: uid, date: date) else { return .stale }
        if let saved = restored, catalog.contains(saved) {
            dailyID = saved; message = nil; return .drawn
        }
        let selected = draw(1)
        guard valid(epoch, uid: uid, date: date) else { return .stale }
        guard selected.count == 1, let id = selected.first, catalog.contains(id) else { message = "Couldn't draw your card. Please try again."; return .failed }
        do {
            try write(uid, TarotDailyRecord(day: date, cardID: id))
            guard valid(epoch, uid: uid, date: date) else { return .stale }
            dailyID = id; message = nil; return .drawn
        } catch { message = "Couldn't keep today's card. Please try again."; return .failed }
    }
    func drawSpread(withoutQuestion: Bool = false) -> DrawOutcome {
        guard isCurrent else { refresh(); return .stale }
        guard pro() else { enforceAccess(); return .requiresPro }
        let uid = owner, date = day, epoch = generation
        let question = withoutQuestion ? "" : String(draft.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000))
        let selected = draw(3)
        let skySign = moonSign()
        guard valid(epoch, uid: uid, date: date), pro() else { enforceAccess(); return .stale }
        guard selected.count == 3, Set(selected).count == 3, selected.allSatisfy(catalog.contains) else {
            message = "Couldn't draw your spread. Please try again."; return .failed
        }
        spreadIDs = selected; spreadQuestion = question.isEmpty ? nil : question; spreadMoonSign = skySign
        if withoutQuestion { draft = "" }
        message = nil; return .drawn
    }
    private func valid(_ epoch: UUID, uid: String, date: String) -> Bool {
        epoch == generation && uid == account() && date == today()
    }
}
