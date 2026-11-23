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
            } header: {
                Text("Readings and account data")
            } footer: {
                Text("These switches control optional reporting. Questions and reading details are still sent to our servers and our third-party reading service when you request a reading. Questions and answers may be retained for support and reliability. Signed-in profiles and journal entries sync to your account. Palm readings send the photo you choose to that service to write the reading.")
            }
        }
        .listStyle(.insetGrouped).orbitaraList()
        .navigationTitle("Usage and diagnostics")
        .task { reporting.screen(.privacy) }
    }
}
