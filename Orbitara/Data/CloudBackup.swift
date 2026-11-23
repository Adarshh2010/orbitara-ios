import FirebaseAuth
import FirebaseFirestore
import MapKit

/// The reader's profile in the cloud, so it follows them to a new phone, Android or iPhone
/// (Android: data/CloudBackupManager.kt). The same two documents, with the same fields:
/// users/{uid}/backups/latest holds the profile and the journal, users/{uid} the identity mirror.
/// Writes merge, so the streak Android keeps there is never touched from here.
enum CloudBackup {
    private static let blockedKey = "orbitara.backup.uploadBlockedUid"
    /// Android's cap (CloudBackupManager.MAX_JOURNAL_BYTES), under Firestore's 1 MB document limit.
    private static let maxJournalBytes = 700_000

    /// Restores the account’s private backup or older profile mirror. Missing means both
    /// sources were read successfully and neither contained birth details.
    static func restore(expectedAccount: String, stillCurrent: @escaping @MainActor () -> Bool) async -> ProfileReadResult {
        guard let user = Auth.auth().currentUser, user.uid == expectedAccount, !user.isAnonymous,
              AuthService.shared.accountKey == expectedAccount, stillCurrent(), !Task.isCancelled else { return .accountChanged }
        let users = Firestore.firestore().collection("users").document(user.uid)
        func current() -> Bool {
            !Task.isCancelled && stillCurrent() && Auth.auth().currentUser?.uid == expectedAccount && AuthService.shared.accountKey == expectedAccount
        }
        do {
            let backup = try await users.collection("backups").document("latest").getDocument(source: .server)
            guard current() else { return .accountChanged }
            let fields = backup.data() ?? [:]
            let result: ProfileReadResult
            if let profile = CloudProfileDecoder.profile(from: fields) {
                result = .profile(profile)
            } else {
                let mirror = try await users.getDocument(source: .server)
                guard current() else { return .accountChanged }
                result = CloudProfileDecoder.restore(backup: fields, mirror: mirror.data() ?? [:], fallbackName: user.displayName)
            }
            if case .failed = result { UserDefaults.standard.set(user.uid, forKey: blockedKey) }
            else { UserDefaults.standard.removeObject(forKey: blockedKey) }
            if let journal = backup.get("journal") as? String, !journal.isEmpty {
                JournalStore.shared.mergeRestored(journal, expectedAccount: user.uid)
            }
            let streak = backup.get("streak") as? Int ?? 0
            let claimed = (backup.get("unlockedMilestones") as? [Any] ?? []).compactMap { ($0 as? Int) ?? ($0 as? NSNumber)?.intValue }
            if streak > 0 || !claimed.isEmpty { StreakStore.shared.restore(streak: streak, milestones: claimed) }
            guard case .profile(var profile) = result else { return result }
            await locate(&profile)
            guard current() else { return .accountChanged }
            return .profile(profile)
        } catch {
            guard current() else { return .accountChanged }
            UserDefaults.standard.set(user.uid, forKey: blockedKey)
            return .failed
        }
    }

    /// True when the last restore failed, so this phone does not know the account's real state.
    static var isUploadBlocked: Bool {
        guard let uid = Auth.auth().currentUser?.uid else { return false }
        return UserDefaults.standard.string(forKey: blockedKey) == uid
    }

    /// Saves the profile for a signed-in account. Quietly does nothing for an anonymous session,
    /// offline, or while uploads are blocked.
    static func sync(_ profile: UserProfile, expectedAccount: String) async {
        guard let user = Auth.auth().currentUser, user.uid == expectedAccount,
              AuthService.shared.accountKey == expectedAccount,
              !user.isAnonymous, !isUploadBlocked, ProfileStore.shared.recoveryPhase == .none,
              ProfileStore.shared.profile == profile else { return }
        let lease = ProfileStore.shared.lease
        let users = Firestore.firestore().collection("users").document(user.uid)

        var backup: [String: Any] = [
            "updatedAt": FieldValue.serverTimestamp(),
            "profile_name": profile.name,
            "profile_birthDay": profile.birthDay,
            "profile_birthMonth": profile.birthMonth,
            "profile_birthYear": profile.birthYear,
            "profile_birthTime": profile.birthTime,
            "profile_birthPlace": profile.birthPlace,
            "profile_gender": profile.gender,
            "profile_prof_status": profile.professionalStatus,
            "profile_coreFocus": profile.coreFocus,
        ]
        if (0 ... 10).contains(profile.lifeScore) { backup["profile_lifeScore"] = profile.lifeScore }
        backup["streak"] = StreakStore.shared.current
        backup["unlockedMilestones"] = Array(StreakStore.shared.unlocked).sorted()
        // The reader's own words are the one thing they could not recreate on a new phone.
        if let journal = JournalStore.shared.exportJSON(maxBytes: maxJournalBytes) {
            backup["journal"] = journal
        } else if !JournalStore.shared.loadFailed && JournalStore.shared.entries.isEmpty {
            backup["journal"] = "[]"
        }

        var mirror: [String: Any] = [
            "uid": user.uid,
            "userId": user.uid,
            "email": String((user.email ?? "").prefix(320)),
            "updatedAt": FieldValue.serverTimestamp(),
            "streak": min(StreakStore.shared.current, 100_000),
            "name": String(profile.name.prefix(120)),
            "gender": String(profile.gender.prefix(40)),
            "birthPlace": String(profile.birthPlace.prefix(200)),
        ]
        if (1 ... 12).contains(profile.birthMonth), (1 ... 31).contains(profile.birthDay) {
            mirror["zodiacSign"] = SunSign.name(profile: profile).uppercased()
            mirror["birthDate"] = String(format: "%@-%02d-%02d", profile.birthYear, profile.birthMonth, profile.birthDay)
        }

        try? await users.collection("backups").document("latest").setData(backup, merge: true)
        guard Auth.auth().currentUser?.uid == expectedAccount, AuthService.shared.accountKey == expectedAccount,
              ProfileStore.shared.isCurrent(lease), ProfileStore.shared.recoveryPhase == .none,
              ProfileStore.shared.profile == profile else { return }
        try? await users.setData(mirror, merge: true)
    }

    static func clearSyncState() {
        UserDefaults.standard.removeObject(forKey: blockedKey)
    }

    /// The backup keeps the birthplace as words only (Android looks it up when it needs it), so
    /// the coordinates and time zone the chart needs are found again here. Best effort.
    private static func locate(_ profile: inout UserProfile) async {
        guard !profile.birthPlace.isEmpty else { return }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = profile.birthPlace
        request.resultTypes = .address
        guard let item = try? await MKLocalSearch(request: request).start().mapItems.first else { return }
        profile.latitude = item.placemark.coordinate.latitude
        profile.longitude = item.placemark.coordinate.longitude
        profile.timeZoneId = item.timeZone?.identifier
    }
}
