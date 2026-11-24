import SwiftUI
import UIKit
import UserNotifications

struct NotificationSettingsView: View {
    let profile: UserProfile

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var status: UNAuthorizationStatus?
    @State private var states: [String: Bool] = [:]
    @State private var owner: ProfileSessionLease?
    @State private var record: DailyLoopSettingsStore.Record?
    @State private var saveFailed = false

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
            if let record, owner == DailyLoopRuntime.session {
                Section {
                    Picker("Daily notifications", selection: setting(\.mode, fallback: .reminders)) {
                        Text("Fixed reminders").tag(DailyLoopSettings.Mode.reminders)
                        Text("Personalized").tag(DailyLoopSettings.Mode.contextual)
                        Text("Off").tag(DailyLoopSettings.Mode.off)
                    }
                } footer: {
                    Text("Personalized notifications use your activity and recent questions on this iPhone. You can turn off Ask in Topics.")
                }
                if saveFailed {
                    Text("Couldn't save your changes. Please try again.")
                        .foregroundStyle(.secondary)
                }
                if record.resetRequired {
                    Button("Retry clearing notification history") {
                        guard let owner else { return }
                        DailyLoopRuntime.settings.retryReset(expected: owner)
                        reload()
                        Task { await DailyReminders.reschedule(profile: profile) }
                    }
                }
                switch record.settings.mode {
                case .reminders: fixedReminders
                case .contextual: contextualSettings(record.settings)
                case .off: EmptyView()
                }
            } else if status != nil {
                Text("Notification preferences are unavailable right now.")
                    .foregroundStyle(.secondary)
                Button("Retry") { Task { await refresh() } }
            }
            WeeklyEmailSection(profile: profile)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.canvas.ignoresSafeArea())
        .tint(.gold)
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: DailyLoopRuntime.session) { await refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await refresh() } }
        }
    }

    private var fixedReminders: some View {
            Section("Fixed reminders") {
                ForEach(DailyReminders.slots) { slot in
                    Toggle(isOn: Binding(
                        get: { states[slot.id] ?? DailyReminders.isOn(slot) },
                        set: { on in
                            guard owner == DailyLoopRuntime.session, DailyLoopRuntime.record?.settings.mode == .reminders else { return }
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

    @ViewBuilder private func contextualSettings(_ settings: DailyLoopSettings) -> some View {
        Section {
            Picker("Daily limit", selection: setting(\.frequency, fallback: .personalizedOnly)) {
                Text("One").tag(DailyLoopPolicy.Frequency.minimal)
                Text("Two").tag(DailyLoopPolicy.Frequency.personalizedOnly)
                Text("Three").tag(DailyLoopPolicy.Frequency.all)
            }
            Picker("Preview", selection: setting(\.privacy, fallback: .discreet)) {
                Text("Full").tag(DailyLoopContent.Privacy.full)
                Text("Discreet").tag(DailyLoopContent.Privacy.discreet)
                Text("Minimal").tag(DailyLoopContent.Privacy.minimal)
            }
            Toggle("Deliver silently", isOn: setting(\.silent, fallback: false))
        } footer: {
            Text("Full previews may show personal details on your Lock Screen.")
        }
        Section {
            Toggle("Use my usual morning time", isOn: Binding(
                get: { record?.settings.usesUsualMorning ?? true },
                set: { on in update { $0.morningFollowsRoutine = on } }
            ))
            if !settings.usesUsualMorning {
                DatePicker("Morning", selection: timeSetting(\.morning, fallback: 480), displayedComponents: .hourAndMinute)
            }
            Toggle("Use my usual evening time", isOn: Binding(
                get: { record?.settings.usesUsualEvening ?? true },
                set: { on in update { $0.eveningFollowsRoutine = on } }
            ))
            if !settings.usesUsualEvening {
                DatePicker("Evening", selection: timeSetting(\.evening, fallback: 1080), displayedComponents: .hourAndMinute)
            }
        } header: {
            Text("Preferred times")
        } footer: {
            Text("Quiet hours can prevent delivery at a preferred time.")
        }
        Section("Quiet hours") {
            Toggle("Quiet hours", isOn: setting(\.quietHours.enabled, fallback: true))
            if settings.quietHours.enabled {
                DatePicker("From", selection: timeSetting(\.quietHours.start, fallback: 1350), displayedComponents: .hourAndMinute)
                DatePicker("Until", selection: timeSetting(\.quietHours.end, fallback: 405), displayedComponents: .hourAndMinute)
                if settings.quietHours.start == settings.quietHours.end {
                    Text("Daily notifications are quiet all day.").foregroundStyle(.secondary)
                }
            }
        }
        Section("Topics") {
            ForEach(DailyLoopSettings.Category.allCases, id: \.self) { category in
                Toggle(category == .ask ? "Ask" : category.rawValue.capitalized, isOn: Binding(
                    get: { record?.settings.categories.contains(category) == true },
                    set: { on in
                        update {
                            if on { $0.categories.insert(category) }
                            else { $0.categories.remove(category) }
                        }
                    }
                ))
            }
        }
    }

    private func setting<Value>(_ key: WritableKeyPath<DailyLoopSettings, Value>, fallback: Value) -> Binding<Value> {
        Binding(get: { record?.settings[keyPath: key] ?? fallback },
                set: { value in update { $0[keyPath: key] = value } })
    }

    private func timeSetting(_ key: WritableKeyPath<DailyLoopSettings, Int>, fallback: Int) -> Binding<Date> {
        let binding = setting(key, fallback: fallback)
        return Binding(get: {
            let minute = binding.wrappedValue
            return Calendar.current.date(from: DateComponents(hour: minute / 60, minute: minute % 60)) ?? .now
        }, set: { date in
            let calendar = Calendar.current
            binding.wrappedValue = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
        })
    }

    private func update(_ change: (inout DailyLoopSettings) -> Void) {
        guard let owner, owner == DailyLoopRuntime.session,
              let before = DailyLoopRuntime.settings.snapshot(expected: owner) else { return }
        var settings = before.settings
        change(&settings)
        guard settings != before.settings else { return }
        let result = DailyLoopRuntime.settings.update(settings, expected: owner)
        reload()
        saveFailed = result == .unavailable
        if record != before {
            Task { await DailyLoopRuntime.refreshAfterSettingsChange(profile: profile, expected: owner) }
        }
    }

    private func reload() {
        owner = DailyLoopRuntime.session
        record = DailyLoopRuntime.record
    }

    private func refresh() async {
        let current = DailyLoopRuntime.session
        let authorization = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        guard !Task.isCancelled, current == DailyLoopRuntime.session else { return }
        status = authorization
        reload()
        await DailyReminders.reschedule(profile: profile)
        await PushService.synchronize()
    }

    private func time(_ slot: DailyReminders.Slot) -> String {
        guard let date = Calendar.current.date(from: DateComponents(hour: slot.hour, minute: slot.minute)) else { return "" }
        return date.formatted(date: .omitted, time: .shortened)
    }
}
