import Foundation
import OrbitaraCore
import SwiftUI

/// The Sunday "Your week" email (backend: weeklyEmailService.js). The backend writes it for the
/// reader's sidereal rising sign, so the app sends that sign (and the time zone and region the
/// email's weekdays and consent rules use) whenever the profile is in reach.
///
/// Consent: agreeing to the Terms and Privacy Policy at sign-up includes the weekly email, so it is
/// on for everyone until they turn it off, here or by the link in every email.
@MainActor
enum WeeklyEmailPrefs {
    private static var region: String { Locale.current.region?.identifier ?? "" }

    private static func key(_ owner: String) -> String { "weeklyEmail.enabled.\(owner)" }

    /// What the switch shows: the reader's own choice, else the regional default.
    static func isOn(owner: String) -> Bool {
        if let stored = UserDefaults.standard.object(forKey: key(owner)) as? Bool { return stored }
        return true
    }

    static func set(_ on: Bool, owner: String, profile: UserProfile?) {
        UserDefaults.standard.set(on, forKey: key(owner))
        Task { await sync(profile: profile, enabled: on) }
    }

    /// Sends the signs, offset and region; with [enabled] also the reader's choice.
    static func sync(profile: UserProfile?, enabled: Bool? = nil) async {
        guard AuthService.shared.isSignedIn else { return }
        var body: [String: Any] = [
            "tzOffsetMinutes": TimeZone.current.secondsFromGMT() / 60,
        ]
        if region.count == 2 { body["country"] = region }
        if let enabled { body["enabled"] = enabled }
        if let profile {
            let rising = ReaderRising.sign(for: profile)
            body["risingSign"] = rising >= 0 ? rising : NSNull()
            if let year = Int(profile.birthYear), (1 ... 12).contains(profile.birthMonth), (1 ... 31).contains(profile.birthDay) {
                body["birthDate"] = String(format: "%04d-%02d-%02d", year, profile.birthMonth, profile.birthDay)
            }
            let first = profile.name.split(separator: " ").first.map(String.init) ?? ""
            if !first.isEmpty { body["firstName"] = first }
        }
        _ = await BackendClient.send("/email-prefs", method: "POST", json: body)
    }
}

/// The switch, in Notifications.
struct WeeklyEmailSection: View {
    let profile: UserProfile?
    @State private var on = false
    private var owner: String { AuthService.shared.accountKey }

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { on }, set: { value in
                on = value
                WeeklyEmailPrefs.set(value, owner: owner, profile: profile)
            })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your week, by email").textStyle(.bodyLarge).foregroundStyle(.ink)
                    Text("Every Sunday: what the week brings in your chart, one practice and one question to write about.")
                        .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                }
            }
        } header: {
            Text("Email")
        } footer: {
            Text("Sent to the email on your account. Every email has an unsubscribe link.")
        }
        .listRowBackground(Color.card)
        .onAppear { on = WeeklyEmailPrefs.isOn(owner: owner) }
    }
}
