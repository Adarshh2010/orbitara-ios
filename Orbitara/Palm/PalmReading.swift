import Foundation

struct PalmReading: Codable, Equatable {
    struct Trace: Codable, Equatable, Identifiable {
        let id: String
        let points: [[Double]]
    }
    struct Metric: Codable, Equatable {
        let clarity: Int
        let strength: Int?
        let length: String?
    }
    let isValidPalm: Bool
    let lifeLine: String
    let heartLine: String
    let headLine: String
    let mounts: String
    let traces: [Trace]
    let metrics: [String: Metric]

    func text(for area: PalmArea) -> String {
        switch area { case .heart: heartLine; case .head: headLine; case .life: lifeLine; case .mounts: mounts }
    }
}

enum PalmArea: String, CaseIterable, Identifiable {
    case heart, head, life, mounts
    var id: String { rawValue }
    var title: String {
        switch self { case .heart: "Heart line"; case .head: "Head line"; case .life: "Life line"; case .mounts: "Mounts" }
    }
    var trait: String {
        switch self { case .heart: "Emotional depth"; case .head: "Focus and reasoning"; case .life: "Vitality and resilience"; case .mounts: "Ambition and confidence" }
    }
    var subtitle: String {
        switch self { case .heart: "The way you let someone in"; case .head: "The conversations inside your head"; case .life: "How you find your feet again"; case .mounts: "What you reach for" }
    }
    var lore: String {
        switch self {
        case .heart: "Classical palmists follow the upper crease from beneath the little finger towards the index finger. Its curve and ending belong to their symbolic language of affection and emotional expression."
        case .head: "The head line crosses the middle of the palm. Classical readings compare its direction and its relationship to the life line when discussing practical thought, imagination and independence."
        case .life: "The life line surrounds the thumb’s fleshy base, traditionally called the mount of Venus. Here it is a reflection on pace and change, never a measure of how long you will live."
        case .mounts: "The raised areas of the palm take names from classical mythology. Jupiter sits beneath the index finger, Apollo beneath the ring finger, Venus at the thumb and Luna along the outer palm."
        }
    }
}

nonisolated struct PalmPhoto: Codable, Equatable, Sendable {
    let jpeg: Data
    let width: Int
    let height: Int
}

struct PalmSession: Codable {
    let owner: String
    let requestID: String
    let createdAt: Date
    let photo: PalmPhoto
    let userName: String
    let gender: String
    let goal: String
    var response: Data?

    func isUsable(owner uid: String, now: Date = .now) -> Bool {
        owner == uid && UUID(uuidString: requestID) != nil && createdAt <= now.addingTimeInterval(300)
            && now.timeIntervalSince(createdAt) < 86_400 && photo.jpeg.count <= 2_100_000
            && photo.width >= 200 && photo.height >= 200 && (response?.count ?? 0) <= 512_000
    }

    var body: [String: Any] {
        var reader: [String: String] = [:]
        if !gender.isEmpty { reader["gender"] = gender }
        if !goal.isEmpty { reader["goal"] = goal }
        return ["base64Image": photo.jpeg.base64EncodedString(), "userName": userName,
                "requestId": requestID, "reader": reader]
    }
}
