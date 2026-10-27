import Foundation

/// Today's reading for a sign (Android: CosmicOracleManager.DailyHoroscopeResult), as the backend
/// serves it: one shared reading per sign per day, generated once and cached server-side.
struct DailyReading: Codable, Equatable {
    var headline = ""
    var text = ""
    var embrace: [String] = []
    var release: [String] = []
    /// The one planet or house behind today's reading, in plain words.
    var why = ""
    /// One thing to do today, starting with a verb.
    var todo = ""
    var mood = ""
    var luckyColor = ""
    var luckyNumber = 0
    var focus = ""
    /// Life-area bars, 0...1, keyed by the server's category names. Empty when the sky could not
    /// be read, in which case nothing is drawn rather than neutral bars that look measured.
    var scores: [String: Double] = [:]

    enum CodingKeys: String, CodingKey {
        case headline, text, embrace, release, why, todo, mood, luckyColor, luckyNumber, focus, scores
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        headline = (try? c.decode(String.self, forKey: .headline)) ?? ""
        text = (try? c.decode(String.self, forKey: .text)) ?? ""
        embrace = (try? c.decode([String].self, forKey: .embrace)) ?? []
        release = (try? c.decode([String].self, forKey: .release)) ?? []
        why = (try? c.decode(String.self, forKey: .why)) ?? ""
        todo = (try? c.decode(String.self, forKey: .todo)) ?? ""
        mood = (try? c.decode(String.self, forKey: .mood)) ?? ""
        luckyColor = (try? c.decode(String.self, forKey: .luckyColor)) ?? ""
        luckyNumber = (try? c.decode(Int.self, forKey: .luckyNumber)) ?? 0
        focus = (try? c.decode(String.self, forKey: .focus)) ?? ""
        scores = (try? c.decode([String: Double].self, forKey: .scores)) ?? [:]
    }
}

/// The shared daily horoscope (Android: DailyHoroscopeRepository with
/// BackendApiClient.fetchSharedHoroscope): `GET /horoscope/daily?sign=&date=` on the same backend,
/// for the reader's own local date, cached on the phone so a returning reader sees it at once.
/// Never generated per reader.
enum DailyHoroscopeService {
    /// The reader's local date as the backend expects it, e.g. "2026-10-20".
    static func dateKey(_ date: Date = .now, zone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 2000, c.month ?? 1, c.day ?? 1)
    }

    static func cached(sign: String, date: String) -> DailyReading? {
        UserDefaults.standard.data(forKey: cacheKey(sign, date)).flatMap { try? JSONDecoder().decode(DailyReading.self, from: $0) }
    }

    /// The reading from the backend, cached on success. Nil while the backend is still
    /// generating that sign (503) or unreachable: "not yet", never cached as "nothing today".
    static func fetch(sign: String, date: String) async -> DailyReading? {
        guard let base = BackendConfig.url,
              var components = URLComponents(url: base.appending(path: "horoscope/daily"), resolvingAgainstBaseURL: false)
        else { return nil }
        components.queryItems = [URLQueryItem(name: "sign", value: sign.lowercased()), URLQueryItem(name: "date", value: date)]
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let reading = try? JSONDecoder().decode(DailyReading.self, from: data),
              !reading.text.isEmpty
        else { return nil }
        UserDefaults.standard.set(data, forKey: cacheKey(sign, date))
        return reading
    }

    private static func cacheKey(_ sign: String, _ date: String) -> String {
        "orbitara.daily.\(sign.lowercased()).\(date)"
    }
}

/// The backend address, from Config/Secrets.xcconfig through Info.plist.
enum BackendConfig {
    static let url: URL? = {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "OrbitaraBackendURL") as? String,
              raw.hasPrefix("http")
        else { return nil }
        return URL(string: raw)
    }()
}
