import Foundation

@MainActor enum DebugLaunch { static var homeProfile: UserProfile? }
@MainActor enum AvatarCatalogBridge {
    static func randomID(_ gender: String) -> String { "portrait-old" }
    static func contains(_ id: String) -> Bool { ["portrait-old", "portrait-new"].contains(id) }
}
@MainActor final class AuthService {
    static let shared = AuthService()
    var accountKey = "reader-A"
    var profileIdentity: ProfileIdentity { .init(key: accountKey, isGuest: true) }
}
@MainActor enum CloudBackup {
    struct Request { let profile: UserProfile; let expectedAccount: String }
    static var requests: [Request] = []
    static func sync(_ profile: UserProfile, expectedAccount: String) async {
        requests.append(Request(profile: profile, expectedAccount: expectedAccount))
    }
}

@main enum ProfileEditChecks {
    @MainActor static func main() async throws {
        let suite = "orbitara.profile-edits.fixture.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ProfileStore(defaults: defaults)
        var base = UserProfile()
        base.name = "Priya Shah"; base.birthDay = 18; base.birthMonth = 6; base.birthYear = "1998"
        base.gender = "Female"; base.coreFocus = "Love"; base.lifeScore = 6; base.avatarId = "portrait-old"
        func reset(_ profile: UserProfile? = nil) { store.save(profile ?? base, backup: false) }
        func expect(_ error: ProfileStore.EditError, _ draft: UserProfile, original: UserProfile? = nil, owner: String = "reader-A") {
            let before = store.profile
            do {
                try store.saveEdits(draft, original: original ?? base, expectedAccount: owner)
                preconditionFailure("Expected \(error)")
            } catch let actual as ProfileStore.EditError { precondition(actual == error) }
            catch { preconditionFailure("Unexpected error: \(error)") }
            precondition(store.profile == before, "Rejected edits must not partially write")
        }
        var filled = base
        filled.name = "  Priya   Patel  "; filled.birthTime = "08:45"
        filled.birthPlace = "Mumbai, India"; filled.latitude = 19.076; filled.longitude = 72.8777; filled.timeZoneId = "Asia/Kolkata"
        reset()
        precondition(store.updateAvatar("portrait-new", expectedAccount: "reader-A"))
        var latest = store.profile!; latest.coreFocus = "Family"; latest.lifeScore = 8
        store.save(latest, backup: false)
        try store.saveEdits(filled, original: base, expectedAccount: "reader-A")
        let saved = store.profile!
        precondition(saved.name == "Priya Patel" && saved.birthTime == "08:45" && saved.timeZoneId == "Asia/Kolkata")
        precondition(saved.avatarId == "portrait-new" && saved.coreFocus == "Family" && saved.lifeScore == 8)
        precondition(ProfileStore(defaults: defaults).profile == saved, "Merged edits must survive reopening")

        reset()
        var repeatedPlace = filled; repeatedPlace.birthPlace = "  Mumbai, India  "
        try store.saveEdits(repeatedPlace, original: base, expectedAccount: "reader-A")
        let firstPlaceSave = store.profile
        try store.saveEdits(repeatedPlace, original: base, expectedAccount: "reader-A")
        precondition(store.profile == firstPlaceSave && store.profile?.birthPlace == "Mumbai, India",
                     "Normalized place edits must be idempotent too")

        reset(saved)
        var locked = saved; locked.birthTime = "09:00"
        expect(.lockedDetails, locked, original: saved)
        locked = saved; locked.birthDay = 19
        expect(.lockedDetails, locked, original: saved)
        locked = saved; locked.birthPlace = "Another city"
        expect(.lockedDetails, locked, original: saved)

        reset()
        var invalid = base; invalid.name = "  "
        expect(.invalidDetails, invalid)
        invalid.name = String(repeating: "A", count: 41)
        expect(.invalidDetails, invalid)
        for time in ["24:00", "12:60", "8:5", "12:30 PM"] {
            invalid = base; invalid.birthTime = time; expect(.invalidDetails, invalid)
        }
        for latitude in [91.0, Double.nan, Double.infinity] {
            invalid = filled; invalid.latitude = latitude; expect(.invalidDetails, invalid)
        }
        invalid = filled; invalid.longitude = -181; expect(.invalidDetails, invalid)
        invalid = filled; invalid.timeZoneId = "not/a/zone"; expect(.invalidDetails, invalid)
        for time in ["00:00", "23:59"] {
            reset(); var draft = base; draft.birthTime = time
            try store.saveEdits(draft, original: base, expectedAccount: "reader-A")
            precondition(store.profile?.birthTime == time)
        }

        reset()
        var first = base; first.birthTime = "10:00"
        try store.saveEdits(first, original: base, expectedAccount: "reader-A")
        var second = base; second.birthTime = "10:30"
        expect(.profileChanged, second)
        try store.saveEdits(first, original: base, expectedAccount: "reader-A")
        precondition(store.profile?.birthTime == "10:00", "An identical completed edit is idempotent")
        second = base; second.name = "New name"
        try store.saveEdits(second, original: base, expectedAccount: "reader-A")
        precondition(store.profile?.birthTime == "10:00", "A name-only draft cannot erase a newly supplied time")

        reset()
        latest = base; latest.name = "Updated elsewhere"; store.save(latest, backup: false)
        var nameConflict = base; nameConflict.name = "My old draft"
        expect(.profileChanged, nameConflict)
        var placeOnly = filled; placeOnly.name = base.name
        try store.saveEdits(placeOnly, original: base, expectedAccount: "reader-A")
        precondition(store.profile?.name == "Updated elsewhere")
        reset()
        latest = base; latest.birthDay = 1; store.save(latest, backup: false)
        expect(.profileChanged, filled)
        store.clear(); expect(.profileChanged, filled)
        reset()
        AuthService.shared.accountKey = "reader-B"
        expect(.accountChanged, filled)

        // Queued work must check its owner before reaching the Firebase adapter.
        for _ in 0..<100 { await Task.yield() }
        CloudBackup.requests = []
        AuthService.shared.accountKey = "reader-A"
        store.save(base)
        AuthService.shared.accountKey = "reader-B"
        for _ in 0..<1000 {
            if !CloudBackup.requests.isEmpty { break }
            await Task.yield()
        }
        precondition(CloudBackup.requests.isEmpty, "An old session's queued backup must not start after its owner changes")
        AuthService.shared.accountKey = "reader-A"
        store.save(base)
        for _ in 0..<1000 { if !CloudBackup.requests.isEmpty { break }; await Task.yield() }
        precondition(CloudBackup.requests.count == 1 && CloudBackup.requests[0].expectedAccount == "reader-A")
        print("Profile edit checks passed: real-store merging, persistence, validation, immutable details, concurrent edits, cleared/stale accounts and queued backup owner capture. No real account or cloud write was used.")
    }
}
