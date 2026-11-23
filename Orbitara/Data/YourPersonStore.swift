import Foundation
import Observation

/// The account's person and server-authoritative change allowance. Pending first saves stay local
/// until that same account's server state confirms that no person is already saved.
@MainActor @Observable final class YourPersonStore {
    static let shared = YourPersonStore()

    struct Person: Codable, Equatable {
        var name: String
        var day: Int
        var month: Int
        var year: Int
        /// Optional, "HH:mm" 24-hour. With a place it gives their rising sign and exact Moon.
        var birthTime: String? = nil
        /// Optional, as picked from the place search; its coordinates and zone stay on this iPhone.
        var birthPlace: String? = nil
        var latitude: Double? = nil
        var longitude: Double? = nil
        var timeZoneId: String? = nil
        var moment: BirthMoment? {
            guard let birthTime, !birthTime.isEmpty, let birthPlace, !birthPlace.isEmpty,
                  let latitude, let longitude, let timeZoneId else { return nil }
            return BirthMoment(time: birthTime, place: birthPlace, latitude: latitude, longitude: longitude, timeZoneId: timeZoneId)
        }
        var birthDate: Date? { Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: day)) }
        var sign: String { SunSign.name(month: month, day: day) }
        var firstName: String { name.split(separator: " ").first.map(String.init) ?? name }
        var askQuestion: String {
            "What stands out in my relationship with \(firstName) right now? Where could we understand each other better?"
        }
    }
    enum SaveResult: Equatable { case saved, limitReached(nextFreeChange: Date?), failed(String) }
    struct Reply { let status: Int; let data: Data }
    private struct Record: Codable {
        var schema = 1
        var owner: String
        var person: Person?
        var pending = false
        var changesLeft = 0
        var credits = 0
        var nextFreeMs: Int64?
    }
    private struct Ticket: Equatable { let lease: ProfileSessionLease; let revision: UUID; let generation: UUID }
    private var record: Record?
    private var revision = UUID()
    private var generation = UUID()
    private var activeWrite: Ticket?
    private(set) var loadFailed = false
    private let defaults: UserDefaults
    private let identity: @MainActor () -> ProfileIdentity
    private let session: @MainActor () -> ProfileSessionLease
    private let request: @MainActor (String, [String: Any]?, String) async -> Reply?
    private static let key = "orbitara.person.record.v1"
    private static let legacy = ["orbitara.person", "orbitara.person.pending", "orbitara.person.owner", "orbitara.person.changesLeft", "orbitara.person.nextFree", "orbitara.person.changeCredits"]
    private var owned: Record? { record?.owner == identity().key ? record : nil }
    var current: Person? { owned?.person }
    var changesLeft: Int { owned?.changesLeft ?? 0 }
    var changeCredits: Int { owned?.credits ?? 0 }
    var nextFreeChangeAt: Date? { owned?.nextFreeMs.map { Date(timeIntervalSince1970: Double($0) / 1000) } }
    static let nameMax = 40

    init(defaults: UserDefaults = .standard,
         identity: @escaping @MainActor () -> ProfileIdentity = { AuthService.shared.profileIdentity },
         session: @escaping @MainActor () -> ProfileSessionLease = { ProfileStore.shared.lease },
         request: @escaping @MainActor (String, [String: Any]?, String) async -> Reply? = { method, body, owner in
             guard let reply = await BackendClient.send("partner", method: method, json: body, expectedAccount: owner) else { return nil }
             return Reply(status: reply.status, data: reply.data)
         }) {
        self.defaults = defaults; self.identity = identity; self.session = session; self.request = request
        load()
        #if DEBUG
        if DebugLaunch.homeProfile != nil, current == nil {
            record = Record(owner: identity().key, person: Person(name: "Sam", day: 9, month: 11, year: 1997))
        }
        #endif
    }

    private func load() {
        record = nil; loadFailed = false
        if let bytes = defaults.data(forKey: Self.key) {
            guard let value = try? JSONDecoder().decode(Record.self, from: bytes), value.schema == 1,
                  !value.owner.isEmpty, value.person.map({ Self.valid($0) }) ?? true else { loadFailed = true; return }
            record = value
            return
        }
        guard let bytes = defaults.data(forKey: "orbitara.person") else { return }
        guard let person = try? JSONDecoder().decode(Person.self, from: bytes), Self.valid(person) else { loadFailed = true; return }
        // An old record with no owner is a guest draft, never an existing account's person.
        let previous = defaults.string(forKey: "orbitara.person.owner") ?? ""
        let owner = previous.isEmpty && identity().isGuest ? identity().key : previous
        var migrated = Record(owner: owner, person: person, pending: defaults.bool(forKey: "orbitara.person.pending"),
                              changesLeft: max(0, defaults.integer(forKey: "orbitara.person.changesLeft")),
                              credits: max(0, defaults.integer(forKey: "orbitara.person.changeCredits")))
        let ms = defaults.double(forKey: "orbitara.person.nextFree")
        migrated.nextFreeMs = ms > 0 ? Int64(exactly: ms) : nil
        record = migrated
        if !owner.isEmpty { _ = commit(migrated) }
    }

    static func validate(name: String, birthday: Date) -> String? {
        let clean = cleanName(name)
        if clean.isEmpty { return "Add their name." }
        if clean.count > nameMax { return "A shorter name, please. \(nameMax) letters at most." }
        if Calendar(identifier: .gregorian).component(.year, from: birthday) < 1900 { return "That year doesn't look right." }
        if birthday > .now { return "That date is still to come." }
        return nil
    }
    static func cleanName(_ raw: String) -> String {
        raw.components(separatedBy: .controlCharacters).joined(separator: " ").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    func save(name: String, birthday: Date, time: String? = nil, place: BirthPlace? = nil,
              expectedSession: ProfileSessionLease? = nil) async -> SaveResult {
        guard expectedSession == nil || expectedSession == session() else { return .failed("Your account changed. Reopen this page to continue.") }
        if let problem = Self.validate(name: name, birthday: birthday) { return .failed(problem) }
        guard !loadFailed else { return .failed("Your saved person couldn't be opened. Connect to Orbitara and try loading it again before saving changes.") }
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: birthday)
        var person = Person(name: Self.cleanName(name), day: parts.day ?? 0, month: parts.month ?? 0, year: parts.year ?? 0)
        person.birthTime = time.flatMap(BirthMoment.normalizedTime)
        if let place {
            person.birthPlace = place.name; person.latitude = place.latitude
            person.longitude = place.longitude; person.timeZoneId = place.timeZoneId
        }
        guard Self.valid(person) else { return .failed("Please check their name and date of birth.") }
        let ticket = ticket(), reader = identity(), prior = owned
        guard !writing(in: ticket) else { return .failed("Another save is still finishing. Try again in a moment.") }
        activeWrite = ticket
        defer { finishWrite(ticket) }
        let pendingFirst = prior?.person == nil || prior?.pending == true
        let reply = reader.isGuest ? nil : await request("POST", Self.payload(person), reader.key)
        guard matches(ticket) else { return .failed("Your account or saved person changed. Please reopen this page and try again.") }
        let json = reply.flatMap { try? JSONSerialization.jsonObject(with: $0.data) as? [String: Any] }
        switch reply?.status {
        case .some(200..<300):
            guard let json, let saved = Self.parse(json["partner"], local: person) else { return .failed("We couldn't confirm the saved details. Try loading your person again.") }
            var next = prior ?? Record(owner: reader.key, person: nil)
            next.person = saved; next.pending = false; Self.applyCounters(json, to: &next)
            return commit(next) ? .saved : .failed("Couldn't save these details on this iPhone. Please try again.")
        case 402:
            if let json {
                var next = prior ?? Record(owner: reader.key, person: nil)
                if let server = Self.parse(json["partner"], local: prior?.person) { next.person = server; next.pending = false }
                Self.applyCounters(json, to: &next); _ = commit(next)
            }
            return .limitReached(nextFreeChange: nextFreeChangeAt)
        case 401, 403: return .failed("Please sign in again to save your person.")
        case 400: return .failed("Please check their name and date of birth.")
        default:
            guard pendingFirst else { return .failed("We couldn't reach Orbitara, so the saved details haven't changed. Try again when you're online.") }
            var next = prior ?? Record(owner: reader.key, person: nil)
            next.person = person; next.pending = true
            return commit(next) ? .saved : .failed("Couldn't save these details on this iPhone. Please try again.")
        }
    }

    @discardableResult func refresh() async -> Bool {
        let reader = identity()
        guard !reader.isGuest else { return false }
        let ticket = ticket()
        guard !writing(in: ticket), let reply = await request("GET", nil, reader.key),
              matches(ticket), !writing(in: ticket), (200..<300).contains(reply.status),
              let json = try? JSONSerialization.jsonObject(with: reply.data) as? [String: Any],
              json["partner"] is NSNull || Self.parse(json["partner"]) != nil else { return false }
        var next = owned ?? Record(owner: reader.key, person: nil)
        if let server = Self.parse(json["partner"], local: next.person) { next.person = server; next.pending = false }
        else if next.pending, let local = next.person {
            // A concurrently saved person wins in the same server transaction.
            activeWrite = ticket
            defer { finishWrite(ticket) }
            guard let restored = await request("PUT", Self.payload(local), reader.key), matches(ticket),
                  (200..<300).contains(restored.status),
                  let restoredJSON = try? JSONSerialization.jsonObject(with: restored.data) as? [String: Any],
                  let saved = Self.parse(restoredJSON["partner"], local: local) else { return false }
            next.person = saved; next.pending = false
            Self.applyCounters(restoredJSON, to: &next)
            return commit(next)
        } else { next.person = nil; next.pending = false }
        if next.person == nil, owned == nil, record != nil { return true }
        Self.applyCounters(json, to: &next)
        return commit(next)
    }

    /// Called only after Auth verifies creation/linking of a new account.
    func claimGuestForSignup(source: ProfileIdentity, owner: String) {
        guard source.isGuest, identity().key == owner, !identity().isGuest,
              let old = record, old.owner == source.key, old.pending, let person = old.person else { return }
        _ = commit(Record(owner: owner, person: person, pending: true))
    }

    func identityChanged(from previous: ProfileIdentity, to next: ProfileIdentity) {
        generation = UUID()
        guard previous.isGuest, next.isGuest, let old = record, old.owner == previous.key,
              old.pending, let person = old.person else { return }
        _ = commit(Record(owner: next.key, person: person, pending: true))
    }

    func clear(owner: String? = nil) {
        generation = UUID()
        guard owner == nil || record?.owner == owner || record?.owner == "local" else { return }
        defaults.removeObject(forKey: Self.key)
        Self.legacy.forEach(defaults.removeObject)
        record = nil; loadFailed = false; revision = UUID()
    }
    private func ticket() -> Ticket { Ticket(lease: session(), revision: revision, generation: generation) }
    private func matches(_ ticket: Ticket) -> Bool { ticket.lease == session() && ticket.revision == revision && ticket.generation == generation }
    private func writing(in ticket: Ticket) -> Bool {
        activeWrite?.lease == ticket.lease && activeWrite?.generation == ticket.generation
    }
    private func finishWrite(_ ticket: Ticket) {
        if activeWrite == ticket { activeWrite = nil }
    }
    private static func payload(_ person: Person) -> [String: Any] {
        ["name": person.name, "day": person.day, "month": person.month, "year": person.year,
         "birthTime": person.birthTime ?? "", "birthPlace": person.birthPlace ?? ""]
    }
    @discardableResult private func commit(_ value: Record) -> Bool {
        guard !value.owner.isEmpty, let bytes = try? JSONEncoder().encode(value) else { return false }
        defaults.set(bytes, forKey: Self.key)
        Self.legacy.forEach(defaults.removeObject)
        record = value; loadFailed = false; revision = UUID()
        return true
    }
    private static func applyCounters(_ json: [String: Any], to value: inout Record) {
        if let changes = json["changesLeft"] as? Int { value.changesLeft = max(0, changes) }
        if let credits = json["credits"] as? Int { value.credits = max(0, credits) }
        if json["nextFreeChangeAt"] is NSNull { value.nextFreeMs = nil }
        else if let ms = json["nextFreeChangeAt"] as? Double, ms > 0 { value.nextFreeMs = Int64(exactly: ms) }
    }
    private static func same(_ a: Person, _ b: Person) -> Bool { a.name.caseInsensitiveCompare(b.name) == .orderedSame && a.day == b.day && a.month == b.month && a.year == b.year }
    private static func valid(_ person: Person) -> Bool {
        guard let date = person.birthDate, validate(name: person.name, birthday: date) == nil else { return false }
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return parts.year == person.year && parts.month == person.month && parts.day == person.day
    }
    /// The server's person. Its birth time and place win; a server that does not keep them yet
    /// sends the person back without, and the ones entered here for the same person are kept.
    /// The place's coordinates live only on this iPhone, so they follow the same place name.
    private static func parse(_ value: Any?, local: Person? = nil) -> Person? {
        guard let json = value as? [String: Any], let name = json["name"] as? String,
              let day = json["day"] as? Int, let month = json["month"] as? Int, let year = json["year"] as? Int else { return nil }
        var person = Person(name: cleanName(name), day: day, month: month, year: year)
        guard valid(person) else { return nil }
        let serverTime = (json["birthTime"] as? String).flatMap(BirthMoment.normalizedTime)
        let serverPlace = (json["birthPlace"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let local = local.flatMap { same($0, person) ? $0 : nil }
        person.birthTime = json["birthTime"] is String ? serverTime : local?.birthTime
        person.birthPlace = json["birthPlace"] is String ? serverPlace.flatMap { $0.isEmpty ? nil : $0 } : local?.birthPlace
        if let local, local.birthPlace == person.birthPlace {
            person.latitude = local.latitude; person.longitude = local.longitude; person.timeZoneId = local.timeZoneId
        }
        return person
    }
}
