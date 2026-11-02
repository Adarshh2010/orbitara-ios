import Foundation

/// Only explicit app destinations are accepted. An incoming question is a draft, never a send.
nonisolated enum AppLink: Equatable, Sendable {
    case home, moon, ask(String?), journal, explore, profile, orba, sound
    case tarot, palm, compatibility, year2027, birthChart, numerology
    case invite(String?)
    case skyEvent(String)

    static func parse(_ url: URL) -> AppLink? {
        guard url.scheme?.lowercased() == "orbitara", url.user == nil, url.password == nil,
              url.port == nil, url.path.isEmpty || url.path == "/" else { return nil }
        switch url.host?.lowercased() {
        case "today", "home", "horoscope": return .home
        case "moon": return .moon
        case "journal": return .journal
        case "explore": return .explore
        case "profile": return .profile
        case "orba": return .orba
        case "sound": return .sound
        case "tarot", "daily-card": return .tarot
        case "palm", "palmistry": return .palm
        case "match", "compatibility": return .compatibility
        case "forecast2027", "year2027", "year-2027": return .year2027
        case "natal": return .birthChart
        case "numerology": return .numerology
        case "sky-event":
            let fields = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            guard fields.count == 1, fields[0].name == "id", let id = fields[0].value, !id.isEmpty, id.count <= 80,
                  id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "_-".contains($0)) }) else { return nil }
            return .skyEvent(id)
        case "invite":
            let raw = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "ref" }?.value
            if let raw, raw.count > 12 { return nil }
            return .invite(raw)
        case "ask":
            let fields = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            for key in ["question", "q", "prefill"] {
                if let value = fields.first(where: { $0.name == key })?.value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
                    return .ask(String(value.prefix(key == "question" ? 6000 : 300)))
                }
            }
            return .ask(nil)
        default: return nil
        }
    }
}
