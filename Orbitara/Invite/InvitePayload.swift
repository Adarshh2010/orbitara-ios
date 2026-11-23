import Foundation

enum InviteAudience: String, CaseIterable, Identifiable {
    case friend, partner, story
    var id: String { rawValue }
    var title: String { switch self { case .friend: "A friend"; case .partner: "Your partner"; case .story: "Your story" } }
    var detail: String { switch self { case .friend: "With your constellation"; case .partner: "Compare your two charts"; case .story: "A card for your story" } }
}

enum InvitePayload {
    static func text(audience: InviteAudience, code: String, listing: String? = Bundle.main.object(forInfoDictionaryKey: "OrbitaraAppStoreURL") as? String) -> String {
        var link = URLComponents()
        link.scheme = "orbitara"; link.host = "invite"; link.queryItems = [.init(name: "ref", value: code)]
        let opening = audience == .partner ? "Let's compare our charts on Orbitara." : "I've been asking Orbitara about love, work and what's next."
        var text = "\(opening) You get 5 free questions; I get 5 after your first answered question. On iPhone, enter my code \(code) in Profile → Invite a friend after creating an account.\n\nOpen my invite in Orbitara: \(link.url!.absoluteString)"
        var attribution = URLComponents()
        attribution.queryItems = [.init(name: "utm_source", value: "orbitara_app"), .init(name: "utm_medium", value: "invite"),
            .init(name: "utm_campaign", value: "friend_invite"), .init(name: "ref", value: code)]
        var other = URLComponents()
        other.scheme = "https"; other.host = "play.google.com"; other.path = "/store/apps/details"
        other.queryItems = [.init(name: "id", value: "com.orbitara.astrology"), .init(name: "referrer", value: attribution.query)]
        // App Review 2.3.10: no other platform is named inside the iPhone app, so the line says "Other phones".
        if let url = other.url { text += "\n\nOther phones: \(url.absoluteString)" }
        if let raw = listing,
           let url = URL(string: raw), url.scheme == "https", url.host == "apps.apple.com",
           url.lastPathComponent.hasPrefix("id"), Int(url.lastPathComponent.dropFirst(2)) != nil,
           url.user == nil, url.password == nil {
            text += "\n\nGet Orbitara: \(url.absoluteString)"
        }
        return text
    }
}
