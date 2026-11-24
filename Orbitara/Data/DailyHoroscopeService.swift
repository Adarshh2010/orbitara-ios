import Foundation

/// Today's reading for a sign (Android: CosmicOracleManager.DailyHoroscopeResult), as the backend
/// serves it: one shared reading per sign per day, generated once and cached server-side.
nonisolated struct DailyReading: Codable, Equatable, Sendable {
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
    /// A short phrase that completes "Today may feel like …" on the Sun tab.
    var sunLead = ""
    /// A generic fallback must not be described as a measured reading for this sign/day.
    var isGeneralGuidance = false
    /// Life-area bars, 0...1, keyed by the server's category names. Empty when the sky could not
    /// be read, in which case nothing is drawn rather than neutral bars that look measured.
    var scores: [String: Double] = [:]

    var isPublished: Bool {
        !isGeneralGuidance && ReadingText.isUsable(text)
    }

    func sunOpening(firstName: String) -> String {
        let name = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = "Today may feel like"
        let raw = sunLead.trimmingCharacters(in: .whitespacesAndNewlines)
        let separator = raw.dropFirst(prefix.count).first
        let repeatsPrefix = raw.lowercased().hasPrefix(prefix.lowercased()) &&
            (separator == nil || separator?.isWhitespace == true || separator == ":" || separator == "—")
        let suffix = repeatsPrefix
            ? String(raw.dropFirst(prefix.count).drop(while: { $0.isWhitespace || $0 == ":" || $0 == "—" }))
            : raw
        // No phrase (a reading made before the server wrote one): the day's own theme finishes the
        // sentence, so the opener still changes daily. Only with neither, the stock phrase.
        let theme = focus.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: ".!?,;:")).trimmingCharacters(in: .whitespaces)
        let themePhrase: String? = theme.contains(where: \.isLetter) && theme.count <= 60
            ? "it's all about " + theme.prefix(1).lowercased() + theme.dropFirst() + "." : nil
        let phrase = suffix.contains(where: \.isLetter) ? suffix
            : themePhrase ?? "a day to pause and notice what needs your attention."
        let opening = name.isEmpty ? prefix : "\(name), today may feel like"
        let ending = phrase.last.map { ".!?".contains($0) } == true ? "" : "."
        return "\(opening) \(phrase)\(ending)"
    }

    init(guidanceHeadline: String, text: String, why: String, todo: String) {
        headline = guidanceHeadline
        self.text = text
        self.why = why
        self.todo = todo
        isGeneralGuidance = true
    }

    enum CodingKeys: String, CodingKey {
        case headline, text, embrace, release, why, todo, mood, luckyColor, luckyNumber, focus, sunLead, scores, isGeneralGuidance
    }

    private enum LegacyKeys: String, CodingKey { case risingLead }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func field(_ key: CodingKeys) -> String {
            ReadingText.optional((try? c.decode(String.self, forKey: key)) ?? "")
        }
        func picks(_ key: CodingKeys) -> [String] {
            ((try? c.decode([String].self, forKey: key)) ?? []).filter(ReadingText.isUsable)
        }
        headline = field(.headline)
        text = (try? c.decode(String.self, forKey: .text)) ?? ""
        embrace = picks(.embrace)
        release = picks(.release)
        why = field(.why)
        todo = field(.todo)
        mood = field(.mood)
        luckyColor = field(.luckyColor)
        luckyNumber = (try? c.decode(Int.self, forKey: .luckyNumber)) ?? 0
        focus = field(.focus)
        sunLead = field(.sunLead)
        if sunLead.isEmpty, let legacy = try? decoder.container(keyedBy: LegacyKeys.self),
           let lead = try? legacy.decode(String.self, forKey: .risingLead) {
            sunLead = ReadingText.optional(lead)
        }
        isGeneralGuidance = try c.decodeIfPresent(Bool.self, forKey: .isGeneralGuidance) ?? false
        scores = (try? c.decode([String: Double].self, forKey: .scores)) ?? [:]
    }
}

@MainActor final class DailySignRequests {
    private var inFlight: [String: Task<DailyReading?, Never>] = [:]
    private var retryAfter: [String: TimeInterval] = [:]
    private let now: () -> TimeInterval

    init(now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.now = now
    }

    func read(key: String, cached: () -> DailyReading?, download: @escaping @MainActor () async -> DailyReading?) async -> DailyReading? {
        guard !Task.isCancelled else { return nil }
        if let reading = cached() { return reading }
        if let pending = inFlight[key] { return await pending.value }
        let instant = now()
        retryAfter = retryAfter.filter { $0.value > instant }
        guard retryAfter[key] == nil else { return nil }

        let pending = Task {
            let reading = await download()
            if reading == nil { retryAfter[key] = now() + 20 }
            inFlight[key] = nil
            return reading
        }
        inFlight[key] = pending
        return await pending.value
    }
}

/// The shared daily horoscope (Android: DailyHoroscopeRepository with
/// BackendApiClient.fetchSharedHoroscope): `GET /horoscope/daily?sign=&date=` on the same backend,
/// for the reader's own local date, cached on the phone so a returning reader sees it at once.
/// Never generated per reader.
enum DailyHoroscopeService {
    @MainActor private static let requests = DailySignRequests()
    /// The reader's local date as the backend expects it, e.g. "2026-10-20".
    static func dateKey(_ date: Date = .now, zone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 2000, c.month ?? 1, c.day ?? 1)
    }

    static func cached(sign: String, date: String) -> DailyReading? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey(sign, date)) else { return nil }
        return decodePublished(data)
    }

    /// The reading from the backend, cached on success. Nil while the backend is still
    /// generating that sign (503) or unreachable: "not yet", never cached as "nothing today".
    @MainActor static func fetch(sign: String, date: String, timeout: TimeInterval = 15) async -> DailyReading? {
        await requests.read(key: cacheKey(sign, date), cached: { cached(sign: sign, date: date) }) {
            await download(sign: sign, date: date, timeout: timeout)
        }
    }

    @MainActor private static func download(sign: String, date: String, timeout: TimeInterval) async -> DailyReading? {
        guard let base = BackendConfig.url,
              var components = URLComponents(url: base.appending(path: "horoscope/daily"), resolvingAgainstBaseURL: false)
        else { return nil }
        components.queryItems = [URLQueryItem(name: "sign", value: sign.lowercased()), URLQueryItem(name: "date", value: date)]
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request), !Task.isCancelled,
              (response as? HTTPURLResponse)?.statusCode == 200,
              let reading = decodePublished(data)
        else { return nil }
        UserDefaults.standard.set(data, forKey: cacheKey(sign, date))
        return reading
    }

    private static func decodePublished(_ data: Data) -> DailyReading? {
        guard data.count <= 262_144, let reading = try? JSONDecoder().decode(DailyReading.self, from: data),
              reading.isPublished else { return nil }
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
