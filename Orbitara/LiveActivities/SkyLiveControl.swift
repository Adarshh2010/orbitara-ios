import SwiftUI

struct SkyLiveControl: View {
    let target: String
    @State private var owner = AuthService.shared.accountKey
    private var store: SkyLiveStore { SkyLiveBridge.shared }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                Task {
                    if store.isFollowing(target) { await store.stop(target, expectedAccount: owner) }
                    else { await store.start(target, expectedAccount: owner) }
                }
            } label: {
                HStack {
                    if store.isWorking(target) { ProgressView() }
                    else { Image(systemName: store.isFollowing(target) ? "stop.circle" : "livephoto") }
                    Text(store.isFollowing(target) ? "Stop Live Activity" : "Follow on Lock Screen")
                }.frame(minHeight: 44)
            }
            .buttonStyle(.borderless).tint(.gold)
            .disabled(owner != AuthService.shared.accountKey || store.isWorking(target))
            Text("Follow for up to 8 hours. Countdown times use calculated sky events. Other details refresh when you open Orbitara.")
                .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            if target == "moon" {
                Text("Moonrise and moonset use your saved birth-place coordinates and this iPhone’s clock. Without coordinates, only the Moon phase is shown.")
                    .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            } else {
                Text("Timed updates become available within 8 hours of the event. Peak-night updates are available on the dates shown.")
                    .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            }
            if let message = store.message, store.messageTarget == target {
                Text(message).textStyle(.todayCaption).foregroundStyle(.inkSecondary).accessibilityAddTraits(.updatesFrequently)
            }
        }
        .task { store.sync() }
    }
}

struct SkyLiveManagementView: View {
    private var store: SkyLiveStore { SkyLiveBridge.shared }
    @State private var owner = AuthService.shared.accountKey
    var body: some View {
        List {
            Section {
                Text("Follow the Moon from Today, or open a sky event in Explore and choose Follow on Lock Screen.")
                Text("You can follow two updates at a time. Orbitara refreshes their sky facts while open and marks older snapshots for refresh. Countdown clocks use the calculated event times.")
            }.listRowBackground(Color.card)
            if !store.authorized {
                Section {
                    Text("Live Activities are turned off for Orbitara. You can allow them in this iPhone’s Settings.")
                }.listRowBackground(Color.card)
            }
            Section("Following") {
                if store.entries.isEmpty { Text("No sky updates are being followed.").foregroundStyle(.inkSecondary) }
                ForEach(store.entries) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        Label(item.snapshot.title, systemImage: item.snapshot.symbol)
                        Text("Following until \(item.endsAt.formatted(date: .omitted, time: .shortened))").font(.caption).foregroundStyle(.inkSecondary)
                        Button("Stop following", role: .destructive) { Task { await store.stop(item.target, expectedAccount: owner) } }
                            .disabled(store.isWorking(item.target) || owner != AuthService.shared.accountKey).frame(minHeight: 44)
                    }
                }
            }.listRowBackground(Color.card)
        }
        .listStyle(.insetGrouped).orbitaraList().navigationTitle("Live Activities")
        .task { await store.reconcile() }
    }
}
