import SwiftUI
import UserNotifications

/// The last step (Android: ui/onboarding/NotificationsAskScreen.kt): one reason to allow
/// notifications, and a switch. The Twins draw themselves in as the picture of the app keeping
/// in touch. The switch asks iOS's permission; Continue always moves on. No time to pick: the
/// reading time is learned from when the reader opens the app.
struct NotificationsAskView: View {
    let onDone: () -> Void

    @State private var on = false

    var body: some View {
        OnboardingQuestion(headline: "Don't miss the day your sky turns") {
            VStack(spacing: 8) {
                EngravedSky(plate: .gemini, placement: .feature, intensity: 1, grain: false)
                    .frame(height: 330)
                    .clipped()
                let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
                Toggle(isOn: Binding(get: { on }, set: { if $0 { turnOn() } })) {
                    Text("Turn on notifications")
                        .textStyle(.todayBody.size(17))
                        .foregroundStyle(.ink)
                }
                .tint(.primaryFill)
                .padding(.horizontal, 22)
                .frame(maxWidth: 420, minHeight: 76)
                .background(Color.card, in: shape)
                .overlay(shape.strokeBorder(Color.hairline, lineWidth: 1))
            }
            .padding(.top, -16)
        } button: {
            ContinueButton(action: onDone)
        }
        .task {
            on = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .authorized
        }
    }

    private func turnOn() {
        guard !on else { return }
        Task {
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            on = granted
            if granted { await PushService.synchronize() }
        }
    }

    /// Whether onboarding needs to ask: only while iOS has not asked yet. Once the reader has
    /// answered, iOS will not show its prompt again, so the step would be a dead switch.
    static func needed() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .notDetermined
    }
}
