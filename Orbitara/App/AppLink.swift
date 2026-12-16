import Foundation

/// Only explicit app destinations are accepted. An incoming question is a draft, never a send.
nonisolated enum AppLink: Equatable, Sendable {
    case home, moon, ask(String?), journal, explore, profile, orba, sound
    case tarot, palm, compatibility, year2027, birthChart, numerology
    case week, skyAhead, moonRitual, pro
    case invite(String?)
    case sky, skyEvents, skyEvent(String), read(String), bigThree(String), chartStudio

    static func parse(_ url: URL) -> AppLink? {
        guard url.scheme?.lowercased() == "orbitara", url.user == nil, url.password == nil,
              url.port == nil, url.fragment == nil, let host = url.host?.lowercased() else { return nil }
        if !url.path.isEmpty, url.path != "/" {
            switch (host, url.path) {
            case ("natal", "/pdf"): return .chartStudio
            case ("compatibility", "/report"): return .compatibility
            default: return nil
            }
        }
        let fields = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func first(_ key: String) -> String? { fields.first { $0.name == key }?.value }
        switch host {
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
        case "natal":
            guard let point = first("bigthree")?.lowercased(), ["sun", "moon", "rising"].contains(point) else { return .birthChart }
            return .bigThree(point)
        case "numerology": return .numerology
        case "week", "your-week": return .week
        case "sky-ahead", "transits": return .skyAhead
        case "moon-ritual", "ritual": return .moonRitual
        // Opens Pro with nothing applied (the coupon note links here).
        case "pro", "premium": return .pro
        case "sky", "celestial":
            guard let id = fields.first(where: { $0.name == "event" }) else { return host == "sky" ? .sky : .skyEvents }
            guard let value = id.value, validID(value) else { return nil }
            return .skyEvent(value)
        case "sky-event", "read":
            guard fields.count == 1, fields[0].name == "id", let id = fields[0].value, validID(id) else { return nil }
            return host == "read" ? .read(id) : .skyEvent(id)
        case "invite":
            let raw = first("ref")
            if let raw, raw.count > 12 { return nil }
            return .invite(raw)
        case "ask":
            for key in ["question", "q", "prefill"] {
                if let value = first(key)?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
                    let limit = key == "question" ? 6000 : 300
                    var units = 0
                    return .ask(String(value.prefix { character in
                        units += String(character).utf16.count
                        return units <= limit
                    }))
                }
            }
            return .ask(nil)
        default: return nil
        }
    }

    private static func validID(_ id: String) -> Bool {
        (1...80).contains(id.count) && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "_-".contains($0)) }
    }
}
