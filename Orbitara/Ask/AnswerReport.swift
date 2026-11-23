import Foundation

nonisolated enum AnswerReportReason: String, CaseIterable, Identifiable, Sendable {
    case harmful, wrong, notMe = "not_me", other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .harmful: "Harmful or offensive"
        case .wrong: "Wrong or misleading"
        case .notMe: "Not about me"
        case .other: "Something else"
        }
    }
}

/// A frozen completed reply and its original account session, captured on an explicit tap.
nonisolated struct AnswerReportTarget: Identifiable, Equatable, Sendable {
    var id = UUID()
    let session: ProfileSessionLease
    let messageID: String
    let question: String
    let answer: String
}

/// The existing Android/Firestore contract. The SDK adds the server timestamp at write time.
nonisolated struct AnswerReportPayload: Equatable, Sendable {
    static let noteLimit = 500
    let reason: AnswerReportReason
    let note: String
    let answer: String
    let question: String
    let messageID: String
    let appVersion: String

    init?(target: AnswerReportTarget, reason: AnswerReportReason, note: String, appVersion: String) {
        let answer = Self.prefix(target.answer, limit: 8000)
        let messageID = Self.prefix(target.messageID, limit: 120)
        guard !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !messageID.isEmpty else { return nil }
        self.reason = reason
        self.note = Self.prefix(note.trimmingCharacters(in: .whitespacesAndNewlines), limit: Self.noteLimit)
        self.answer = answer
        self.question = Self.prefix(target.question, limit: 2000)
        self.messageID = messageID
        self.appVersion = Self.prefix(appVersion, limit: 40)
    }

    var fields: [String: String] {
        ["reason": reason.rawValue, "note": note, "answer": answer, "question": question,
         "messageId": messageID, "appVersion": appVersion]
    }

    /// Android bounds UTF-16 strings. Keep whole user-visible characters within the same bound.
    static func prefix(_ value: String, limit: Int) -> String {
        guard limit > 0 else { return "" }
        var used = 0
        return String(value.prefix { character in
            let count = String(character).utf16.count
            guard used + count <= limit else { return false }
            used += count
            return true
        })
    }
}
