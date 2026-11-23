import Foundation

/// Authenticated requests use their token receipt's UID. Public reads use an installation ID.
@MainActor enum ClientID {
    private static let key = "orbitara.installId"
    static var installation: String {
        if let existing = UserDefaults.standard.string(forKey: key), !existing.isEmpty { return existing }
        let id = UUID().uuidString.lowercased()
        UserDefaults.standard.set(id, forKey: key)
        return id
    }
    static var current: String {
        AuthService.shared.user == nil ? installation : AuthService.shared.accountKey
    }
}
