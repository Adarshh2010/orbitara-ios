import SwiftUI
import UserNotifications

/// iOS permission is requested explicitly, with a separate way to finish onboarding.
struct NotificationsAskView: View {
    let onDone: () -> Void

    @State private var status: UNAuthorizationStatus?
    @State private var requesting = false

    private var allowed: Bool { status == .authorized || status == .provisional || status == .ephemeral }
    private var permissionTitle: String {
        if requesting { return "Checking permission…" }
        if allowed { return "Notifications allowed" }
        if status == .denied { return "Notifications are off" }
        return "Allow notifications"
    }

    var body: some View {
        OnboardingQuestion(headline: "Don't miss the day your sky turns") {
            VStack(spacing: 8) {
                EngravedSky(plate: .gemini, placement: .feature, intensity: 1, grain: false)
                    .frame(height: 330)
                    .clipped()
                let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
                Button {
                    turnOn()
                } label: {
                    Label(permissionTitle, systemImage: allowed ? "checkmark.circle" : "bell")
                        .textStyle(.todayBody.size(17).weight(.medium))
                        .foregroundStyle(allowed ? Color.inkSecondary : Color.ink)
                        .padding(.horizontal, 22)
                        .frame(maxWidth: 420, minHeight: 64)
                        .background(Color.card, in: shape)
                        .overlay(shape.strokeBorder(Color.hairline, lineWidth: 1))
                }
                .buttonStyle(.orbitaraPress)
                .disabled(requesting || status != .notDetermined)
                if status == .denied {
                    Text("You can allow notifications later in Settings.")
                        .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                }
            }
            .padding(.top, -16)
        } button: {
            ContinueButton(title: allowed ? "Continue" : "Continue without notifications", enabled: !requesting, action: onDone)
        }
        .task(id: ProfileStore.shared.lease) {
            let lease = ProfileStore.shared.lease
            let result = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            guard !Task.isCancelled, ProfileStore.shared.isCurrent(lease) else { return }
            status = result
        }
    }

    private func turnOn() {
        guard status == .notDetermined, !requesting else { return }
        let lease = ProfileStore.shared.lease
        requesting = true
        Task {
            guard !Task.isCancelled, ProfileStore.shared.isCurrent(lease) else { return }
            let center = UNUserNotificationCenter.current()
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
            let result = await center.notificationSettings().authorizationStatus
            guard !Task.isCancelled, ProfileStore.shared.isCurrent(lease) else { return }
            status = result
            requesting = false
            if allowed { await PushService.synchronize() }
        }
    }

    /// Whether onboarding needs to ask: only while iOS has not asked yet. Once the reader has
    /// answered, iOS will not show its prompt again, so the step would be a dead switch.
    static func needed() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .notDetermined
    }
}
