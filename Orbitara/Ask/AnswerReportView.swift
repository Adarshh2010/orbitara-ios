import SwiftUI

struct AnswerReportView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: AnswerReportModel

    init(target: AnswerReportTarget) {
        _model = State(initialValue: AnswerReportModel(target: target,
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
            currentSession: { ProfileStore.shared.lease }, send: { payload, session in
                await AnswerReportBridge.submit(payload, session: session)
            }))
    }

    var body: some View {
        NavigationStack {
            List {
                if model.ownsSession {
                    if model.phase == .sent {
                        Section {
                            ContentUnavailableView("Report sent", systemImage: "checkmark.seal",
                                description: Text("Thank you. Your report has been sent for review."))
                            Button("Done", action: close).frame(minHeight: 44)
                        }.listRowBackground(Color.card)
                    } else {
                        form
                    }
                } else {
                    ContentUnavailableView("Reopen this report", systemImage: "flag",
                        description: Text("Return to the answer and open Report again."))
                }
            }
            .listStyle(.insetGrouped).orbitaraList()
            .navigationTitle("Report this answer").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", action: close) } }
            .scrollDismissesKeyboard(.interactively)
        }
        .tint(.gold)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .privacySensitive()
        .onChange(of: ProfileStore.shared.lease) { close() }
        .onDisappear { model.close() }
        .sensoryFeedback(.success, trigger: model.phase == .sent)
    }

    private var form: some View {
        Group {
            Section {
                Text("Your question, this answer and your note are sent privately to Orbitara for review. Very long text may be shortened.")
                    .textStyle(.todayBody).foregroundStyle(.inkSecondary)
            }.listRowBackground(Color.card)
            Section("What was wrong with it?") {
                ForEach(AnswerReportReason.allCases) { reason in
                    Button { model.reason = reason } label: {
                        HStack(spacing: 12) {
                            Text(reason.title).textStyle(.todayBody).foregroundStyle(.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            Image(systemName: model.reason == reason ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(model.reason == reason ? Color.gold : Color.inkMuted)
                                .accessibilityHidden(true)
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(model.reason == reason ? .isSelected : [])
                }
            }
            .disabled(!model.canEdit).listRowBackground(Color.card)
            Section {
                TextField("Optional note", text: $model.note, axis: .vertical)
                    .lineLimit(3...8).textStyle(.todayBody)
                    .textInputAutocapitalization(.sentences)
                    .accessibilityLabel("Optional note, up to 500 characters")
                    .disabled(!model.canEdit)
            } header: {
                Text("Optional note")
            } footer: {
                Text("Point out the part that concerned you. Up to 500 characters.")
            }
            .listRowBackground(Color.card)
            if model.phase == .failed {
                Section {
                    Text("Your report couldn’t be confirmed. Check your connection and try again.")
                        .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                        .accessibilityAddTraits(.updatesFrequently)
                }.listRowBackground(Color.card)
            }
            Section {
                Button {
                    Task { await model.submit() }
                } label: {
                    if model.phase == .sending { ProgressView("Sending report") }
                    else { Text("Send report").textStyle(.todayBody.weight(.semibold)) }
                }
                .frame(minHeight: 44).disabled(!model.canSubmit)
                if model.phase == .sending {
                    Text("You can close this while waiting. Your report may wait for a connection before it sends.")
                        .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                }
            }.listRowBackground(Color.card)
        }
    }

    private func close() { model.close(); dismiss() }
}
