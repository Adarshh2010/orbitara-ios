import SwiftUI

/// Keep the tab/navigation destination reachable when a tool is temporarily switched off.
struct FeaturePausedView: View {
    let title: String
    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "moon")
        } description: {
            Text("This feature is taking a short pause. Please check back soon.")
        } actions: {
            Button("Try again") { Task { await RemoteConfigStore.shared.refresh(force: true) } }
                .disabled(RemoteConfigStore.shared.isRefreshing).tint(.gold)
        }
        .foregroundStyle(.ink).background(Color.canvas)
    }
}

struct RemoteFeatureGate: ViewModifier {
    let key: String
    let title: String
    var keepAccess = false
    func body(content: Content) -> some View {
        if RemoteConfigStore.shared.isEnabled(key) || keepAccess { content }
        else { FeaturePausedView(title: title) }
    }
}

struct MaintenanceView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Eyebrow("Orbitara")
                Text("We'll be back shortly").textStyle(.heroHeadline).accessibilityAddTraits(.isHeader)
                Text(RemoteConfigStore.shared.current.maintenanceMessage ?? "Orbitara is taking a short pause while we make a few improvements. Your chart, readings and journal are safe. Please check back in a little while.")
                    .textStyle(.todayBody)
                PrimaryPill(RemoteConfigStore.shared.isRefreshing ? "Checking…" : "Try again") {
                    Task { await RemoteConfigStore.shared.refresh(force: true) }
                }.disabled(RemoteConfigStore.shared.isRefreshing)
                if RemoteConfigStore.shared.refreshFailed {
                    Text("We couldn’t check just now. Please try again when you’re connected.")
                        .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                }
            }.padding(28).padding(.top, 80)
        }
        .foregroundStyle(.ink).background(Color.canvas.ignoresSafeArea())
    }
}
