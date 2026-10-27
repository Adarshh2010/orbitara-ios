import Foundation
import Observation

@MainActor @Observable
final class ReadingTimelineModel {
    private(set) var days: [String: TimelineReading] = [:]
    private(set) var window: [String] = []
    private(set) var owner = ""
    private(set) var isLoading = false
    private var generation = UUID()
    private let account: () -> String
    private let records: ReadingRecordStore
    private let dates: (String) -> [String]
    private let cached: (String, String) -> PublishedReading?
    private let fetch: @MainActor @Sendable (String, String) async -> PublishedReading?

    init(account: @escaping () -> String, records: ReadingRecordStore, dates: @escaping (String) -> [String],
         cached: @escaping (String, String) -> PublishedReading?,
         fetch: @escaping @MainActor @Sendable (String, String) async -> PublishedReading?) {
        self.account = account; self.records = records; self.dates = dates; self.cached = cached; self.fetch = fetch
    }

    var isForCurrentAccount: Bool { owner == account() }
    var available: [TimelineReading] { window.compactMap { days[$0] } }

    func load(sign: String, today: String) async {
        let epoch = UUID(); generation = epoch
        owner = account()
        let uid = owner
        records.reset(for: uid)
        window = dates(today)
        days = [:]
        for day in records.days where window.contains(day.dateKey) && !day.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            days[day.dateKey] = TimelineReading(dateKey: day.dateKey, headline: day.headline, text: day.text, seenHere: true)
        }
        var missing: [String] = []
        for key in window.dropFirst() where days[key] == nil {
            if let cached = cached(sign, key), cached.hasWords {
                days[key] = TimelineReading(dateKey: key, headline: cached.headline, text: cached.text, seenHere: false)
            } else { missing.append(key) }
        }
        guard !missing.isEmpty else { isLoading = false; return }
        isLoading = true
        defer { if generation == epoch { isLoading = false } }
        let fetch = fetch
        await withTaskGroup(of: (String, PublishedReading?).self) { group in
            for key in missing { group.addTask { (key, await fetch(sign, key)) } }
            for await (key, reading) in group {
                guard !Task.isCancelled, generation == epoch, uid == account() else { group.cancelAll(); return }
                if let reading, reading.hasWords, days[key] == nil {
                    days[key] = TimelineReading(dateKey: key, headline: reading.headline, text: reading.text, seenHere: false)
                }
            }
        }
    }

    func cancel() { generation = UUID(); isLoading = false }
}
