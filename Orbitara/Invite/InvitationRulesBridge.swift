import Foundation
import OrbitaraCore

struct SharedInvitationRules: InvitationRules {
    private func encode<T: Encodable>(_ value: T) -> String { String(data: (try? JSONEncoder().encode(value)) ?? Data(), encoding: .utf8) ?? "" }
    private func decode<T: Decodable>(_ raw: String?) -> T? { raw.flatMap { try? JSONDecoder().decode(T.self, from: Data($0.utf8)) } }
    func visit(_ state: OfferCounter, holdings: OfferHoldings, now: Int64, day: String) -> OfferPlan? {
        decode(InvitationPolicy.shared.visitJson(state: encode(state), holdings: encode(holdings), now: now, day: day))
    }
    func shown(_ state: OfferCounter, kind: OfferKind, gap: Int, now: Int64, day: String) -> OfferCounter? {
        decode(InvitationPolicy.shared.shownJson(state: encode(state), offer: kind.rawValue, gap: Int32(gap), now: now, day: day))
    }
    func invited(_ state: OfferCounter, now: Int64) -> OfferCounter? { decode(InvitationPolicy.shared.invitedJson(state: encode(state), now: now)) }
    func claimShare(_ state: SharePromptCounter, now: Int64) -> SharePromptCounter? { decode(InvitationPolicy.shared.claimShareJson(state: encode(state), now: now)) }
}
extension InvitationStore {
    static let shared = InvitationStore(defaults: .standard, rules: SharedInvitationRules(), now: { Int64(Date().timeIntervalSince1970 * 1000) })
}
