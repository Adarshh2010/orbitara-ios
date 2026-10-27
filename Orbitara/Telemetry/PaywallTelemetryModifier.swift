import SwiftUI

struct PaywallTelemetryModifier: ViewModifier {
    let surface: TelemetrySurface
    let trigger: TelemetryTrigger
    let entitled: Bool
    let converted: Bool
    @State private var visit: PaywallVisit?
    func body(content: Content) -> some View {
        content.onAppear { begin() }
            .onChange(of: AuthService.shared.accountKey) { visit = nil; begin() }
            .onDisappear {
                guard var current = visit else { return }
                if let event = current.close(owner: AuthService.shared.accountKey, converted: converted, now: .now) {
                    Telemetry.shared.record(event, owner: current.owner)
                }
                visit = nil
            }
    }
    private func begin() {
        guard visit == nil else { return }
        visit = PaywallVisit(owner: AuthService.shared.accountKey, surface: surface, trigger: trigger, started: .now)
        Telemetry.shared.record(.paywall(surface, trigger: trigger, entitled: entitled))
    }
}
