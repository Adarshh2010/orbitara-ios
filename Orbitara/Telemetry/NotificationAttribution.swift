import CryptoKit
import Foundation

/// Discards all notification content before the reporting boundary. The message identity is
/// hashed for in-memory duplicate suppression and is never attached to an event or persisted.
nonisolated struct NotificationAttribution: Equatable, Sendable {
    let source: TelemetryNotificationSource
    let slot: TelemetryNotificationSlot
    let campaign: TelemetryCampaignID?
    let identity: String

    init?(userInfo: [AnyHashable: Any], requestIdentifier: String, remote: Bool) {
        if remote, userInfo["type"] as? String == "campaign_test" { return nil }
        source = remote ? .remote : .local
        if remote {
            let isCampaign = userInfo["type"] as? String == "campaign"
            slot = isCampaign ? .campaign : .unknown
            campaign = isCampaign ? ["campaignId", "campaign_id"].compactMap { key in
                (userInfo[key] as? String).flatMap(TelemetryCampaignID.init)
            }.first : nil
        } else {
            slot = requestIdentifier.hasPrefix("orbitara.daily.morning.") ? .morning
                : requestIdentifier.hasPrefix("orbitara.daily.night.") ? .night : .unknown
            campaign = nil
        }
        // FCM supplies a stable message ID. Fall back to UN's identifier; never use title/body.
        let message = remote ? (["gcm.message_id", "google.message_id"].compactMap { userInfo[$0] as? String }
            .first { !$0.isEmpty && $0.utf8.count <= 256 } ?? requestIdentifier) : requestIdentifier
        guard !message.isEmpty, message.utf8.count <= 1024 else { return nil }
        identity = SHA256.hash(data: Data((source.rawValue + "|" + message).utf8))
            .map { String(format: "%02x", $0) }.joined()
    }

    func event(_ kind: TelemetryNotificationKind) -> ProductEvent {
        .notification(kind, source: source, slot: slot, campaign: campaign)
    }
}

/// A receipt and an open are separate observations. Suppression is bounded and process-local;
/// the backend separately makes per-campaign delivery/open counters idempotent.
nonisolated struct NotificationReceiptLedger {
    private var order: [String] = []
    private var seen: Set<String> = []
    mutating func insert(_ context: NotificationAttribution, kind: TelemetryNotificationKind) -> Bool {
        let key = kind.rawValue + ":" + context.identity
        guard seen.insert(key).inserted else { return false }
        order.append(key)
        if order.count > 256 { seen.remove(order.removeFirst()) }
        return true
    }
}
