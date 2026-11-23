import Foundation

private func expect(_ condition: Bool, _ message: String = "Your person check failed") { precondition(condition, message) }

@MainActor final class AuthService {
    static let shared = AuthService()
    var profileIdentity = ProfileIdentity.local
}
@MainActor final class ProfileStore {
    static let shared = ProfileStore()
    var lease = ProfileSessionLease(owner: "local", epoch: UUID())
}
@MainActor enum BackendClient {
    struct Response { let status: Int; let data: Data }
    static func send(_ path: String, method: String = "GET", json: [String: Any]? = nil, expectedAccount: String? = nil) async -> Response? {
        preconditionFailure("The production adapter must not be used by the fixture")
    }
}
@MainActor enum DebugLaunch { static var homeProfile: UserProfile? { nil } }
enum SunSign { static func name(month: Int, day: Int) -> String { "Fixture" } }

struct BirthPlace {
    let name: String
    let latitude: Double
    let longitude: Double
    let timeZoneId: String
}
struct BirthMoment {
    let time: String
    let place: String
    let latitude: Double
    let longitude: Double
    let timeZoneId: String

    static func normalizedTime(_ value: String) -> String? {
        value.range(of: #"^(?:[01]\d|2[0-3]):[0-5]\d$"#, options: .regularExpression) == nil ? nil : value
    }
}
extension YourPersonStore.Person {
    var place: BirthPlace? {
        guard let birthPlace, let latitude, let longitude, let timeZoneId else { return nil }
        return BirthPlace(name: birthPlace, latitude: latitude, longitude: longitude, timeZoneId: timeZoneId)
    }
}

@MainActor final class PersonHarness {
    var identity = ProfileIdentity(key: "fixture-A", isGuest: false)
    var epoch = UUID()
    var lease: ProfileSessionLease { .init(owner: identity.key, epoch: epoch) }
    var replies: [YourPersonStore.Reply?] = []
    var requests: [(String, [String: Any]?, String)] = []
    var hold = false
    var waiting: [CheckedContinuation<YourPersonStore.Reply?, Never>] = []
    func request(_ method: String, _ body: [String: Any]?, _ owner: String) async -> YourPersonStore.Reply? {
        expect(owner == identity.key && !identity.isGuest)
        requests.append((method, body, owner))
        if hold { return await withCheckedContinuation { waiting.append($0) } }
        expect(!replies.isEmpty)
        return replies.removeFirst()
    }
    func change(_ next: ProfileIdentity, store: YourPersonStore) {
        store.identityChanged(from: identity, to: next); identity = next; epoch = UUID()
    }
    func wait(_ count: Int) async {
        for _ in 0..<1000 { if waiting.count == count { return }; await Task.yield() }
        preconditionFailure("Expected fake person request not reached")
    }
}

@main enum YourPersonChecks {
    @MainActor static func main() async throws {
        let suite = "orbitara.person.fixture.\(UUID())", defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let a = ProfileIdentity(key: "fixture-A", isGuest: false), b = ProfileIdentity(key: "fixture-B", isGuest: false)
        let person = YourPersonStore.Person(name: "Person A", day: 15, month: 6, year: 1990)
        let other = YourPersonStore.Person(name: "Person B", day: 2, month: 9, year: 1991)
        expect(person.askQuestion == "What stands out in my relationship with Person right now? Where could we understand each other better?")
        func reply(_ person: YourPersonStore.Person?, status: Int = 200, changes: Int = 2, credits: Int = 1,
                   includesMoment: Bool = true) -> YourPersonStore.Reply {
            let value = person.map { entry -> Any in
                var fields: [String: Any] = ["name": entry.name, "day": entry.day, "month": entry.month, "year": entry.year]
                if includesMoment {
                    fields["birthTime"] = entry.birthTime ?? ""
                    fields["birthPlace"] = entry.birthPlace ?? ""
                }
                return fields
            } ?? NSNull()
            return .init(status: status, data: try! JSONSerialization.data(withJSONObject: ["partner": value, "changesLeft": changes, "credits": credits, "nextFreeChangeAt": NSNull()]))
        }
        func make(_ h: PersonHarness) -> YourPersonStore {
            YourPersonStore(defaults: defaults, identity: { h.identity }, session: { h.lease }, request: h.request)
        }
        func reset() { defaults.removePersistentDomain(forName: suite) }

        defaults.set(try JSONEncoder().encode(person), forKey: "orbitara.person")
        defaults.set(a.key, forKey: "orbitara.person.owner")
        defaults.set(2, forKey: "orbitara.person.changeCredits")
        let h = PersonHarness(), store = make(h)
        expect(store.current == person && store.changeCredits == 2)
        expect(defaults.data(forKey: "orbitara.person") == nil && defaults.data(forKey: "orbitara.person.record.v1") != nil)
        h.identity = b
        expect(store.current == nil && store.changeCredits == 0 && store.changesLeft == 0)
        expect(make(h).current == nil, "A restart cannot expose another account's person")
        h.identity = a
        h.change(b, store: store)
        h.replies = [nil]; expect(!(await store.refresh()))
        h.change(a, store: store)
        expect(store.current == person, "A failed B refresh must preserve A's existing bytes")

        // Even A -> B -> A invalidates the response and any editor captured in the old session.
        let oldLease = h.lease
        h.hold = true
        let late = Task { await store.refresh() }
        await h.wait(1)
        h.change(b, store: store); h.change(a, store: store)
        h.waiting.removeFirst().resume(returning: reply(other))
        expect(!(await late.value) && store.current == person)
        let requestCount = h.requests.count
        let staleSave = await store.save(name: other.name, birthday: other.birthDate!, expectedSession: oldLease)
        if case .failed = staleSave {} else { preconditionFailure("Stale editor was accepted") }
        expect(h.requests.count == requestCount)
        h.hold = false
        h.replies = [.init(status: 200, data: Data("{}".utf8))]
        expect(!(await store.refresh()) && store.current == person, "Malformed success must not erase a saved person")

        // First/offline saves remain owned; a real server person wins before any pending upload.
        reset()
        let offline = PersonHarness(), pending = make(offline)
        offline.replies = [nil]
        expect(await pending.save(name: person.name, birthday: person.birthDate!) == .saved)
        expect(make(offline).current == person)
        offline.replies = [reply(other)]
        expect(await pending.refresh())
        expect(pending.current == other && offline.requests.map(\.0) == ["POST", "GET"])
        offline.replies = [nil]
        if case .failed = await pending.save(name: person.name, birthday: person.birthDate!) {} else { preconditionFailure("Offline replacement accepted") }
        expect(pending.current == other)
        offline.replies = [reply(other, status: 402, changes: 0, credits: 0)]
        if case .limitReached = await pending.save(name: person.name, birthday: person.birthDate!) {} else { preconditionFailure("Server change limit lost") }
        expect(pending.current == other && pending.changeCredits == 0)

        reset()
        let limited = PersonHarness(), limitedStore = make(limited)
        limited.replies = [reply(other, status: 402, changes: 0, credits: 0)]
        if case .limitReached = await limitedStore.save(name: person.name, birthday: person.birthDate!) {} else { preconditionFailure("Uncached server limit lost") }
        expect(limitedStore.current == other && make(limited).current == other, "A rejected change must retain the server's actual person, never the refused draft")

        reset()
        let upload = PersonHarness(), pendingUpload = make(upload)
        upload.replies = [nil]
        expect(await pendingUpload.save(name: person.name, birthday: person.birthDate!) == .saved)
        upload.replies = [reply(nil), .init(status: 404, data: Data())]
        expect(!(await pendingUpload.refresh()) && pendingUpload.current == person)
        upload.replies = [reply(nil), reply(other)]
        expect(await pendingUpload.refresh() && pendingUpload.current == other)
        expect(upload.requests.map(\.0) == ["POST", "GET", "PUT", "GET", "PUT"])
        upload.replies = [reply(nil)]
        expect(await pendingUpload.refresh() && pendingUpload.current == nil)

        reset()
        let moment = PersonHarness(), momentStore = make(moment)
        var timed = person
        timed.birthTime = "06:40"
        moment.replies = [reply(timed)]
        expect(await momentStore.refresh() && momentStore.current == timed)
        moment.replies = [reply(person, includesMoment: false)]
        expect(await momentStore.refresh() && momentStore.current == timed)
        moment.replies = [reply(person)]
        expect(await momentStore.refresh() && momentStore.current == person)
        moment.replies = [nil]
        if case .failed = await momentStore.save(name: person.name, birthday: person.birthDate!, time: timed.birthTime) {} else {
            preconditionFailure("An offline edit to already-synced details was reported as saved")
        }
        expect(momentStore.current == person)

        // A second save cannot reach the server while a first save is still in flight.
        reset()
        let concurrent = PersonHarness(), writes = make(concurrent)
        concurrent.hold = true
        let first = Task { await writes.save(name: person.name, birthday: person.birthDate!) }
        await concurrent.wait(1)
        let second = Task { await writes.save(name: other.name, birthday: other.birthDate!) }
        if case .failed = await second.value {} else { preconditionFailure("Overlapping save was sent") }
        expect(concurrent.requests.count == 1)
        concurrent.waiting.removeFirst().resume(returning: reply(person))
        expect(await first.value == .saved && writes.current == person)
        let replacement = Task { await writes.save(name: other.name, birthday: other.birthDate!) }
        await concurrent.wait(1)
        concurrent.waiting.removeFirst().resume(returning: reply(other))
        expect(await replacement.value == .saved && writes.current == other)
        writes.clear(owner: b.key)
        expect(writes.current == other, "Targeted cleanup must preserve a different owner's record")
        writes.clear(owner: a.key); expect(writes.current == nil && make(concurrent).current == nil)

        let clearedWrite = Task { await writes.save(name: person.name, birthday: person.birthDate!) }
        await concurrent.wait(1)
        writes.clear(owner: a.key)
        concurrent.waiting.removeFirst().resume(returning: reply(person))
        if case .failed = await clearedWrite.value {} else { preconditionFailure("Cleared store was recreated by a late save") }
        expect(writes.current == nil && make(concurrent).current == nil)

        // Guest continuity is allowed; a private account is never a signup donor.
        reset()
        let guest = PersonHarness(); guest.identity = .local
        let guestStore = make(guest)
        expect(await guestStore.save(name: person.name, birthday: person.birthDate!) == .saved)
        let anonymous = ProfileIdentity(key: "fixture-anonymous", isGuest: true)
        guest.change(anonymous, store: guestStore); expect(guestStore.current == person)
        guest.change(a, store: guestStore); expect(guestStore.current == nil)
        guestStore.claimGuestForSignup(source: anonymous, owner: a.key)
        expect(guestStore.current == person)
        guest.change(b, store: guestStore)
        guestStore.claimGuestForSignup(source: a, owner: b.key)
        expect(guestStore.current == nil)

        reset()
        defaults.set(try JSONEncoder().encode(person), forKey: "orbitara.person")
        let unclaimed = PersonHarness(), unclaimedStore = make(unclaimed)
        expect(unclaimedStore.current == nil && defaults.data(forKey: "orbitara.person") != nil)
        unclaimed.replies = [reply(nil)]
        expect(await unclaimedStore.refresh() && unclaimed.requests.map(\.0) == ["GET"])
        expect(defaults.data(forKey: "orbitara.person") != nil)

        for bytes in [Data("corrupt".utf8), Data("{\"schema\":2,\"owner\":\"fixture-A\"}".utf8)] {
            reset(); defaults.set(bytes, forKey: "orbitara.person.record.v1")
            let broken = PersonHarness(), brokenStore = make(broken)
            expect(brokenStore.loadFailed && brokenStore.current == nil)
            if case .failed = await brokenStore.save(name: person.name, birthday: person.birthDate!) {} else { preconditionFailure("Corrupt cache overwritten") }
            expect(defaults.data(forKey: "orbitara.person.record.v1") == bytes && broken.requests.isEmpty)
            broken.replies = [reply(person)]
            expect(await brokenStore.refresh() && brokenStore.current == person && !brokenStore.loadFailed)
        }
        print("Your person checks passed: owned migration/restart, immediate isolation, A/B/A leases, stale editors/responses, concurrent writes, offline pending confirmation, strict server replies, limits, targeted cleanup, verified guest handoff and corrupt/future preservation. Temporary preferences and fake transport only.")
    }
}
