import Foundation

/// The request that was authorized, including the context and language at that moment.
struct AskRequestPayload: Codable {
    var id: String
    let question: String
    let name: String
    let category: String
    let deep: Bool
    let history: [[String: String]]
    let language: String
    let context: String
    let hasNatalChart: Bool

    var body: [String: Any] {
        ["prompt": question, "userName": name, "category": category,
         "depth": deep ? "deep" : "brief", "metered": true, "requestId": id,
         "history": history, "language": language, "systemOverride": context]
    }
}

struct AskRecoveryRecord: Codable {
    enum Outcome: Codable, Equatable { case awaitingReply, released, answered(String) }

    let schema: Int
    let owner: String
    var payload: AskRequestPayload
    var outcome: Outcome

    init(owner: String, payload: AskRequestPayload) {
        schema = 1
        self.owner = owner
        self.payload = payload
        outcome = .awaitingReply
    }

    var isValid: Bool {
        schema == 1 && !owner.isEmpty && UUID(uuidString: payload.id) != nil
            && !payload.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && payload.question.utf16.count <= 6_000
            && payload.history.count <= 4
            && payload.history.allSatisfy { $0.count == 2 && $0["q"] != nil && $0["a"] != nil }
    }
}

@MainActor struct AskRecoveryStore {
    enum Failure: Error { case changed }
    static let live = AskRecoveryStore(directory: FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Orbitara/AskRecovery", isDirectory: true))
    let directory: URL
    private var storage: QuestionCheckoutStorage { QuestionCheckoutStorage(directory: directory) }
    private static let limit = 262_144

    func read(owner: String) throws -> AskRecoveryRecord? {
        guard let data = try storage.read(owner: owner) else { return nil }
        guard data.count <= Self.limit else { throw CocoaError(.fileReadCorruptFile) }
        let record = try JSONDecoder().decode(AskRecoveryRecord.self, from: data)
        guard record.owner == owner, record.isValid else { throw CocoaError(.fileReadCorruptFile) }
        return record
    }

    func begin(_ record: AskRecoveryRecord) throws {
        if let previous = try read(owner: record.owner) {
            guard case .answered = previous.outcome else { throw Failure.changed }
        }
        try write(record)
    }

    func replace(_ record: AskRecoveryRecord, requestID: String, outcome: AskRecoveryRecord.Outcome) throws {
        guard let previous = try read(owner: record.owner) else { throw Failure.changed }
        if previous.payload.id == record.payload.id, previous.outcome == record.outcome { return }
        guard previous.payload.id == requestID, previous.outcome == outcome else { throw Failure.changed }
        try write(record)
    }

    func matches(_ record: AskRecoveryRecord) throws -> Bool {
        let saved = try read(owner: record.owner)
        return saved?.payload.id == record.payload.id && saved?.outcome == record.outcome
    }

    private func write(_ record: AskRecoveryRecord) throws {
        let data = try JSONEncoder().encode(record)
        guard record.isValid, data.count <= Self.limit else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var folder = directory
        var attributes = URLResourceValues()
        attributes.isExcludedFromBackup = true
        try folder.setResourceValues(attributes)
        try storage.write(data, owner: record.owner)
    }

    func remove(owner: String) throws { try storage.remove(owner: owner) }

    func remove(owner: String, requestID: String?) throws {
        if let requestID {
            guard try read(owner: owner)?.payload.id == requestID else { throw Failure.changed }
        } else if case .success = Result(catching: { try read(owner: owner) }) {
            throw Failure.changed
        }
        try remove(owner: owner)
    }
}
