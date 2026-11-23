import Foundation

/// On-device functional personalization, distinct from optional analytics reporting.
nonisolated struct DailyLoopSignalRecord: Codable, Equatable, Sendable {
    struct Question: Codable, Equatable, Sendable { let text: String; let category: String; let at: Date }
    struct Engagement: Codable, Equatable, Sendable { var sent = 0; var opened = 0 }
    struct Receipt: Codable, Equatable, Sendable {
        let id: String
        let beat: DailyLoopPolicy.Beat
        let at: Date
        var opened = false
    }
    let schema: Int
    let owner: String
    var updatedAt: Date
    var lastOpen: Date?
    var hours = Array(repeating: 0, count: 24)
    var activeDays: [String] = []
    var questions: [Question] = []
    var openQuestion: Question?
    var engagement: [String: Engagement] = [:]
    var receipts: [Receipt] = []
    var variants: [String: Int] = [:]
    var previousDay: String?
    var previousBeats: [DailyLoopPolicy.Beat] = []

    init(owner: String, now: Date) { schema = 1; self.owner = owner; updatedAt = now }
    static func validDate(_ date: Date) -> Bool { (0...253_402_300_799).contains(date.timeIntervalSince1970) }
    static func validDay(_ day: String) -> Bool {
        let parts = day.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) else { return false }
        return DailyLoopPolicy.Day(year: y, month: m, day: d) != nil
    }
    static func validReceipt(_ id: String) -> Bool {
        !id.isEmpty && id.utf8.count <= 128 && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "_-.:".contains($0)) }
    }
    func valid(owner expected: String, now: Date) -> Bool {
        let beats = Set(DailyLoopPolicy.Beat.allCases.map(\.rawValue))
        guard schema == 1, owner == expected, !owner.isEmpty, owner.utf8.count <= 256,
              Self.validDate(updatedAt), updatedAt <= now.addingTimeInterval(300),
              lastOpen.map({ Self.validDate($0) && $0 <= updatedAt }) ?? true,
              hours.count == 24, hours.allSatisfy({ (0...401).contains($0) }), hours.reduce(0,+) <= 401,
              activeDays.count <= 21, Set(activeDays).count == activeDays.count, activeDays.allSatisfy(Self.validDay),
              questions.count <= 6, questions.allSatisfy({ Self.validQuestion($0, limit: 240) && $0.at <= updatedAt }),
              openQuestion.map({ Self.validQuestion($0, limit: 160) && $0.at <= updatedAt }) ?? true,
              engagement.count <= beats.count, engagement.allSatisfy({ key, value in beats.contains(key) && (0...1_000_000).contains(value.sent) && (0...value.sent).contains(value.opened) }),
              receipts.count <= 128, Set(receipts.map(\.id)).count == receipts.count,
              receipts.allSatisfy({ Self.validReceipt($0.id) && Self.validDate($0.at) && $0.at <= updatedAt }),
              variants.count <= beats.count, variants.allSatisfy({ beats.contains($0.key) && (0...10_000).contains($0.value) }),
              previousDay.map(Self.validDay) ?? true, previousBeats.count <= 3,
              Set(previousBeats).count == previousBeats.count else { return false }
        return true
    }
    private static func validQuestion(_ q: Question, limit: Int) -> Bool {
        !q.text.isEmpty && q.text.utf16.count <= limit && q.category.utf16.count <= 40 && Self.validDate(q.at)
    }
    mutating func prune(now: Date, allowsQuestions: Bool) {
        if allowsQuestions {
            questions.removeAll { now.timeIntervalSince($0.at) > 4 * 86_400 }
            if let q = openQuestion, now.timeIntervalSince(q.at) > 48 * 3600 { openQuestion = nil }
        } else {
            questions = []; openQuestion = nil
        }
        receipts.removeAll { now.timeIntervalSince($0.at) > 30 * 86_400 }
        receipts = Array(receipts.suffix(128))
    }
    func recentQuestion(now: Date) -> DailyLoopContent.Question? {
        questions.first { $0.at <= now && now.timeIntervalSince($0.at) <= 4 * 86_400 }
            .map { .init(text: $0.text, category: $0.category) }
    }
    func followUp(now: Date) -> String? {
        guard let q = openQuestion, q.at <= now, now.timeIntervalSince(q.at) <= 48 * 3600 else { return nil }
        return q.text
    }
    func typicalHour(in range: ClosedRange<Int>) -> Int? {
        let indices = range.filter { (0...23).contains($0) }
        guard indices.reduce(0, { $0 + hours[$1] }) >= 4 else { return nil }
        return indices.max { hours[$0] < hours[$1] }
    }
    var learning: [DailyLoopPolicy.Beat: DailyLoopPolicy.Engagement] {
        Dictionary(uniqueKeysWithValues: engagement.compactMap { key, value in
            DailyLoopPolicy.Beat(rawValue: key).map { ($0, .init(sent: value.sent, opened: value.opened)) }
        })
    }
    static func clean(_ text: String, limit: Int) -> String {
        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        var value = "", count = 0
        for character in normalized {
            let size = String(character).utf16.count
            guard count + size <= limit else { break }
            value.append(character); count += size
        }
        return value
    }
}
