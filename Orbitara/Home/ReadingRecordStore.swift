import Foundation
import Observation

@MainActor @Observable
final class ReadingRecordStore {
    private(set) var days: [KeptReading] = []
    private(set) var owner = ""
    private(set) var revision = 0
    private(set) var loadFailed = false
    private(set) var saveFailed = false
    private let storage: ReadingRecordStorage?
    private let account: () -> String
    private let merge: ([KeptReading], KeptReading) -> [KeptReading]?

    init(storage: ReadingRecordStorage?, account: @escaping () -> String,
         merge: @escaping ([KeptReading], KeptReading) -> [KeptReading]?) {
        self.storage = storage; self.account = account; self.merge = merge
        reset(for: account())
    }

    func reset(for uid: String) {
        guard owner != uid else { return }
        owner = uid
        days = []
        reload()
    }

    /// Locked/corrupt files are preserved; callers can retry after the phone is unlocked.
    func reload() {
        do {
            guard let storage else { throw CocoaError(.fileReadUnknown) }
            days = try storage.load(uid: owner)
            loadFailed = false
        } catch { loadFailed = true }
        saveFailed = false
        revision += 1
    }

    @discardableResult
    func record(_ reading: KeptReading, expectedAccount: String) -> Bool {
        guard expectedAccount == account(), reading.hasUsableText else { return false }
        reset(for: expectedAccount)
        guard !loadFailed, let updated = merge(days, reading), let storage else { return false }
        if updated == days { return true }
        do {
            try storage.save(updated, uid: owner)
            days = updated
            saveFailed = false
            revision += 1
            return true
        } catch { saveFailed = true; return false }
    }

    func clear(uid: String) {
        try? storage?.clear(uid: uid)
        if owner == uid {
            days = []; loadFailed = false; saveFailed = false; revision += 1
        }
    }
}
