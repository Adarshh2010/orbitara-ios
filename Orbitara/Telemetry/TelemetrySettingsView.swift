import SwiftUI

struct TelemetrySettingsView: View {
    private var reporting: TelemetryStore { Telemetry.shared }
    var body: some View {
        List {
            Section {
                Toggle("Share app usage", isOn: Binding(get: { reporting.usageEnabled }, set: { reporting.setUsage($0) }))
            } footer: {
                Text("Help us understand which features work well. Usage reports include feature names, purchase activity and notification interactions, never your questions, readings, journal entries, photos or birth details. Turning this off clears usage reports waiting on this iPhone.")
            }
            Section {
                Toggle("Share crash reports", isOn: Binding(get: { reporting.diagnosticsEnabled }, set: { reporting.setDiagnostics($0) }))
            } footer: {
                Text("Help us find crashes and technical failures. We attach fixed error codes and a coded account identifier, never your private writing. A change to automatic crash reporting takes effect fully when you next open Orbitara.")
            }
            Section {
                Link("Read our privacy policy", destination: URL(string: "https://myorbitara.app/privacy.html")!)
            }
        }
        .listStyle(.insetGrouped).orbitaraList()
        .navigationTitle("Usage and diagnostics")
        .task { reporting.screen(.privacy) }
    }
}
