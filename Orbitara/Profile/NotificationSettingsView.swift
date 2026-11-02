import SwiftUI
import UIKit
import UserNotifications

/// Daily notifications (Android: ui/profile/NotificationSettingsSheet.kt), as a native settings
/// page: one switch per reminder with its time, and a way back to iOS Settings when notifications
/// are off for the whole app.
struct NotificationSettingsView: View {
    let profile: UserProfile

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var status: UNAuthorizationStatus?
    @State private var states: [String: Bool] = [:]

    private var allowed: Bool { status == .authorized || status == .provisional }

    var body: some View {
        List {
            if let status, !allowed {
                Section {
                    Button {
                        if status == .notDetermined {
                            Task {
                                _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
                                await refresh()
                            }
                        } else if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                            openURL(url)
                        }
                    } label: {
                        Label(status == .notDetermined ? "Allow notifications" : "Turn on notifications in Settings", systemImage: "bell.badge")
                    }
                }
            }
            Section {
                ForEach(DailyReminders.slots) { slot in
                    Toggle(isOn: Binding(
                        get: { states[slot.id] ?? DailyReminders.isOn(slot) },
                        set: { on in
                            let changed = (states[slot.id] ?? DailyReminders.isOn(slot)) != on
                            states[slot.id] = on
                            DailyReminders.set(slot, on: on)
                            if changed, let measuredSlot = TelemetryReminderSlot(rawValue: slot.id) {
                                Telemetry.shared.record(.notificationSlotToggled(measuredSlot, enabled: on))
                            }
                            Task { await DailyReminders.reschedule(profile: profile) }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(slot.title).textStyle(.bodyLarge).foregroundStyle(.ink)
                                Spacer()
                                Text(time(slot)).textStyle(.bodyMedium).foregroundStyle(.inkSecondary).monospacedDigit()
                            }
                            Text(slot.detail).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                        }
                    }
                    .disabled(!allowed)
                }
            }
            .listRowBackground(Color.card)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.canvas.ignoresSafeArea())
        .tint(.gold)
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
        .task { await refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await refresh() } }
        }
    }

    private func refresh() async {
        status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        await DailyReminders.reschedule(profile: profile)
        await PushService.synchronize()
    }

    private func time(_ slot: DailyReminders.Slot) -> String {
        guard let date = Calendar.current.date(from: DateComponents(hour: slot.hour, minute: slot.minute)) else { return "" }
        return date.formatted(date: .omitted, time: .shortened)
    }
}
