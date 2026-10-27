import Foundation
import Observation

/// "Your person" (Android: data/partner/YourPerson.kt): the one person the reader's love
/// questions and compatibility are read against. The server holds it and decides how often it
/// may change (GET and POST /partner); the phone keeps a copy, and a first person saved while
/// offline or signed out is sent once there is an account to send it to.
@Observable
final class YourPersonStore {
    static let shared = YourPersonStore()

    struct Person: Codable, Equatable {
        var name: String
        var day: Int
        var month: Int
        var year: Int

        var birthDate: Date? {
            Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: day))
        }

        var sign: String { SunSign.name(month: month, day: day) }
        var firstName: String { name.split(separator: " ").first.map(String.init) ?? name }
    }

    enum SaveResult: Equatable {
        case saved
        case limitReached(nextFreeChange: Date?)
        case failed(String)
    }

    private(set) var current: Person?
    private(set) var changesLeft = 0
    private(set) var changeCredits = 0
    private(set) var nextFreeChangeAt: Date?

    static let nameMax = 40

    private let defaults = UserDefaults.standard
    private var generation = UUID()
    private enum Key {
        static let person = "orbitara.person"
        static let pending = "orbitara.person.pending"
        static let owner = "orbitara.person.owner"
        static let changesLeft = "orbitara.person.changesLeft"
        static let credits = "orbitara.person.changeCredits"
        static let nextFree = "orbitara.person.nextFree"
    }

    private init() {
        current = defaults.data(forKey: Key.person).flatMap { try? JSONDecoder().decode(Person.self, from: $0) }
        changesLeft = defaults.integer(forKey: Key.changesLeft)
        changeCredits = defaults.integer(forKey: Key.credits)
        let next = defaults.double(forKey: Key.nextFree)
        nextFreeChangeAt = next > 0 ? Date(timeIntervalSince1970: next / 1000) : nil
        #if DEBUG
        if DebugLaunch.homeProfile != nil, current == nil { current = Person(name: "Sam", day: 9, month: 11, year: 1997) }
        #endif
    }

    /// A reason the details cannot be saved, or nil (Android: YourPerson.validate, same words).
    static func validate(name: String, birthday: Date) -> String? {
        let clean = cleanName(name)
        if clean.isEmpty { return "Add their name." }
        if clean.count > nameMax { return "A shorter name, please. \(nameMax) letters at most." }
        let calendar = Calendar(identifier: .gregorian)
        let year = calendar.component(.year, from: birthday)
        if year < 1900 { return "That year doesn't look right." }
        if birthday > .now { return "That date is still to come." }
        return nil
    }

    static func cleanName(_ raw: String) -> String {
        raw.components(separatedBy: .controlCharacters).joined(separator: " ")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Saves the person. The server decides whether a change is allowed.
    func save(name: String, birthday: Date) async -> SaveResult {
        if let problem = Self.validate(name: name, birthday: birthday) { return .failed(problem) }
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: birthday)
        let person = Person(name: Self.cleanName(name), day: c.day ?? 1, month: c.month ?? 1, year: c.year ?? 2000)
        let pendingFirst = current == nil || defaults.bool(forKey: Key.pending)
        let same = current.map { $0.name.caseInsensitiveCompare(person.name) == .orderedSame && $0.day == person.day && $0.month == person.month && $0.year == person.year } ?? false

        let epoch = generation
        let owner = AuthService.shared.accountKey
        let response = AuthService.shared.isSignedIn
            ? await BackendClient.send("partner", method: "POST", json: ["name": person.name, "day": person.day, "month": person.month, "year": person.year])
            : nil
        guard epoch == generation, owner == AuthService.shared.accountKey else {
            return .failed("Your account changed. Please try again.")
        }
        let json = response.flatMap { try? JSONSerialization.jsonObject(with: $0.data) as? [String: Any] }

        switch response?.status {
        case .some(200 ..< 300):
            applyServer(json ?? [:], fallback: person)
            return .saved
        case 402:
            if let json { applyCounters(json) }
            return .limitReached(nextFreeChange: nextFreeChangeAt)
        case 401, 403:
            return .failed("Please sign in again to save your person.")
        case 400:
            return .failed("Please check their name and date of birth.")
        default:
            if pendingFirst || same {
                write(person, pending: true)
                return .saved
            }
            return .failed(AuthService.shared.isSignedIn
                ? "We couldn't reach Orbitara just now, so your person hasn't changed. Please try again when you're online."
                : "Please sign in to change your person.")
        }
    }

    /// Pulls the server's view, and sends up a person saved while offline.
    @discardableResult
    func refresh() async -> Bool {
        guard AuthService.shared.isSignedIn else { return false }
        let uid = AuthService.shared.accountKey
        if let owner = defaults.string(forKey: Key.owner), owner != uid { clear() }
        let epoch = generation
        guard let response = await BackendClient.send("partner"),
              epoch == generation, uid == AuthService.shared.accountKey, (200 ..< 300).contains(response.status),
              let json = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any]
        else { return false }
        defaults.set(uid, forKey: Key.owner)
        if Self.parse(json["partner"]) == nil, defaults.bool(forKey: Key.pending), let local = current, let birthday = local.birthDate {
            _ = await save(name: local.name, birthday: birthday)
        } else {
            applyServer(json, fallback: nil)
        }
        return epoch == generation && uid == AuthService.shared.accountKey
    }

    /// Signing out: another account's person is never shown.
    func clear() {
        generation = UUID()
        [Key.person, Key.pending, Key.owner, Key.changesLeft, Key.nextFree, Key.credits].forEach(defaults.removeObject)
        current = nil
        changesLeft = 0
        changeCredits = 0
        nextFreeChangeAt = nil
    }

    private func applyServer(_ json: [String: Any], fallback: Person?) {
        applyCounters(json)
        if let person = Self.parse(json["partner"]) ?? fallback {
            write(person, pending: false)
        } else {
            current = nil
            defaults.removeObject(forKey: Key.person)
            defaults.removeObject(forKey: Key.pending)
        }
    }

    private func applyCounters(_ json: [String: Any]) {
        changesLeft = max(0, json["changesLeft"] as? Int ?? changesLeft)
        changeCredits = max(0, json["credits"] as? Int ?? changeCredits)
        if json["nextFreeChangeAt"] is NSNull {
            nextFreeChangeAt = nil
        } else if let ms = json["nextFreeChangeAt"] as? Double, ms > 0 {
            nextFreeChangeAt = Date(timeIntervalSince1970: ms / 1000)
        }
        defaults.set(changesLeft, forKey: Key.changesLeft)
        defaults.set(changeCredits, forKey: Key.credits)
        defaults.set((nextFreeChangeAt?.timeIntervalSince1970 ?? 0) * 1000, forKey: Key.nextFree)
    }

    private func write(_ person: Person, pending: Bool) {
        current = person
        if AuthService.shared.isSignedIn { defaults.set(AuthService.shared.accountKey, forKey: Key.owner) }
        if let data = try? JSONEncoder().encode(person) { defaults.set(data, forKey: Key.person) }
        defaults.set(pending, forKey: Key.pending)
    }

    private static func parse(_ value: Any?) -> Person? {
        guard let json = value as? [String: Any],
              let name = (json["name"] as? String)?.trimmingCharacters(in: .whitespaces), !name.isEmpty
        else { return nil }
        let person = Person(name: name, day: json["day"] as? Int ?? 0, month: json["month"] as? Int ?? 0, year: json["year"] as? Int ?? 0)
        guard let date = person.birthDate, person.year >= 1900, date <= .now else { return nil }
        let components = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return components.year == person.year && components.month == person.month && components.day == person.day ? person : nil
    }
}
