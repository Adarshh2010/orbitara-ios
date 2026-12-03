import SwiftUI

struct CompatibilityMatchResult: View {
    let match: CompatibilityMatch
    let session: ProfileSessionLease
    let onStartOver: () -> Void

    @Environment(AppRouter.self) private var router
    @State private var prepared: PreparedCompatibilityReport?
    @State private var showReport = false
    @State private var reportError: String?
    /// Played once after Check, never when returning to this page.
    @State private var ritualDone = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var ownsSession: Bool { ProfileStore.shared.isCurrent(session) }

    var body: some View {
        Group {
            if ownsSession, !ritualDone, !reduceMotion {
                MatchRitual(yourSign: match.userSign, theirSign: match.subject.sign) {
                    withAnimation(.easeInOut(duration: 0.5)) { ritualDone = true }
                }
                .transition(.opacity)
            } else {
                result.transition(.opacity)
            }
        }
        .sensoryFeedback(.success, trigger: ritualDone)
        .navigationTitle("Your match")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var result: some View {
        List {
            if ownsSession {
                CompatibilityResultSections(match: match)
                Section {
                    Button("Ask about this match", action: askAboutMatch)
                        .textStyle(.todayBody.weight(.semibold))
                }
                .listRowBackground(Color.card)
                Section("Full compatibility report") {
                    Text("Explore the two birth charts together. Read the preview before choosing whether to open the full report.")
                        .textStyle(.todayBody)
                        .foregroundStyle(.inkSecondary)
                    Button("Read the free report preview", action: prepareReport)
                        .textStyle(.todayBody.weight(.semibold))
                    if let reportError {
                        Text(reportError).textStyle(.todayBody).foregroundStyle(.inkSecondary)
                    }
                }
                .listRowBackground(Color.card)
                Section {
                    Button("Check another match", action: onStartOver)
                        .textStyle(.todayBody.weight(.semibold))
                }
                .listRowBackground(Color.card)
            } else {
                ContentUnavailableView("Your account changed", systemImage: "person.crop.circle",
                    description: Text("Return to Compatibility to start a new reading."))
            }
        }
        .listStyle(.insetGrouped)
        .orbitaraList()
        .tint(.gold)
        .navigationDestination(isPresented: $showReport) {
            if ownsSession, let prepared { ReportReaderView(prepared: prepared) }
        }
        .onChange(of: ProfileStore.shared.lease) { showReport = false; prepared = nil; reportError = nil }
        .modifier(RemoteFeatureGate(key: "compatibility", title: "Compatibility"))
    }

    private func askAboutMatch() {
        guard ownsSession, RemoteConfigStore.shared.isEnabled("compatibility") else { return }
        router.askDraft(
            "My Sun sign is \(match.userSign) and theirs is \(match.subject.sign). Where might we understand each other easily, and what’s one difference worth talking through?",
            topic: "Love"
        )
    }

    private func prepareReport() {
        guard ownsSession, RemoteConfigStore.shared.isEnabled("compatibility") else { return }
        guard let report = PreparedCompatibilityReport(profile: match.profile, subject: match.subject) else {
            reportError = "The full report needs both complete birth dates."
            return
        }
        prepared = report
        reportError = nil
        showReport = true
    }
}
