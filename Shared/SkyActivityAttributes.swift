import Foundation
#if os(iOS) && !targetEnvironment(macCatalyst)
import ActivityKit
#endif

nonisolated struct SkyActivityAttributes: Codable, Hashable, Sendable {
    typealias ContentState = SkyLiveSnapshot
    let ownerTag: String
    let target: String
    let startedAt: Date
    let endsAt: Date
}

#if os(iOS) && !targetEnvironment(macCatalyst)
extension SkyActivityAttributes: ActivityAttributes {}
#endif
