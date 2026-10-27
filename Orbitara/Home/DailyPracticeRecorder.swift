import Foundation

nonisolated enum DailyPracticeKind: String { case reading, practice }

/// The journal write is the completion receipt. Failed writes never produce a done label.
@MainActor final class DailyPracticeRecorder {
    private let account: () -> String
    private let today: () -> String
    private let contains: (String) -> Bool
    private let write: (String, String) throws -> Void
    init(account: @escaping () -> String, today: @escaping () -> String, contains: @escaping (String) -> Bool,
         write: @escaping (String, String) throws -> Void) {
        self.account = account; self.today = today; self.contains = contains; self.write = write
    }
    func isDone(owner: String, day: String, kind: DailyPracticeKind = .reading) -> Bool {
        owner == account() && contains("practice:\(kind.rawValue):\(day)")
    }
    @discardableResult func markDone(owner: String, day: String, kind: DailyPracticeKind = .reading, text: String) throws -> Bool {
        guard owner == account(), day == today(), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !isDone(owner: owner, day: day, kind: kind) else { return false }
        try write("practice:\(kind.rawValue):\(day)", text)
        return true
    }
}
