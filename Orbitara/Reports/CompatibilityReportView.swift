import SwiftUI

/// Report partners are drafts owned by this screen, entirely separate from YourPersonStore.
struct CompatibilityReportEntry: View {
    let profile: UserProfile
    @State private var name = ""
    @State private var birthday = Calendar(identifier: .gregorian).date(from: DateComponents(year: 1998, month: 6, day: 15)) ?? .now
    @State private var dateConfirmed = false
    @State private var message: String?
    @State private var prepared: PreparedCompatibilityReport?
    @State private var showingReport = false
    @State private var saved: [ReportArchive.Entry] = []

    var body: some View {
        Form {
            Section {
                Text("The story of you two").textStyle(.heroHeadline)
                Text("What pulls you two together, where you clash, and what keeps it going.")
                    .textStyle(.todayBody).foregroundStyle(.inkSecondary)
            }.listRowBackground(Color.clear)
            Section {
                TextField("Their name", text: $name).textInputAutocapitalization(.words).textContentType(.givenName)
                    .onChange(of: name) { message = nil }
                DatePicker("Their date of birth", selection: $birthday, in: ...Date.now, displayedComponents: .date)
                    .environment(\.calendar, Calendar(identifier: .gregorian))
                    .datePickerStyle(.wheel).labelsHidden().accessibilityLabel("Their date of birth")
                    .onChange(of: birthday) { dateConfirmed = false }
                Button {
                    dateConfirmed = true
                } label: {
                    Label(dateConfirmed ? "Date confirmed" : "Use \(birthday.formatted(.dateTime.day().month(.wide).year()))", systemImage: dateConfirmed ? "checkmark.circle.fill" : "calendar")
                }
            } header: {
                Text("Who is this report for?")
            } footer: {
                Text("Enter their full date of birth. This is separate from Your person and doesn’t change who your love questions are read against.")
            }.listRowBackground(Color.card)
            Section {
                Button("Read the free preview") { prepare() }
                    .disabled(!dateConfirmed || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } footer: {
                Text("The preview is free. Opening it doesn’t use a report allowance. Birth times aren’t assumed; an uncertain Moon sign is left out.")
            }.listRowBackground(Color.card)
            if let message { Section { Text(message).foregroundStyle(.red) } }
            if !saved.isEmpty, AuthService.shared.isSignedIn {
                Section("Saved reports") {
                    ForEach(saved) { entry in
                        NavigationLink { ArchivedReportView(entry: entry) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.document.title).textStyle(.todayBody)
                                Text(entry.document.dateLine).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                            }
                        }
                    }
                }.listRowBackground(Color.card)
            }
        }
        .scrollContentBackground(.hidden).background(Color.canvas).tint(.gold)
        .navigationTitle("Compatibility reports").navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showingReport) {
            if let prepared { ReportReaderView(prepared: prepared) }
        }
        .onAppear { refreshSaved() }
        .onChange(of: AuthService.shared.accountKey) { showingReport = false; prepared = nil; refreshSaved() }
        .modifier(RemoteFeatureGate(key: "compatibility", title: "Compatibility reports"))
    }

    private func refreshSaved() {
        saved = AuthService.shared.isSignedIn ? ReportArchive.list(uid: AuthService.shared.accountKey).filter { $0.document.reportKind == .compatibility } : []
    }
    private func prepare() {
        if let problem = YourPersonStore.validate(name: name, birthday: birthday) { message = problem; return }
        guard let report = PreparedCompatibilityReport(profile: profile, name: name, birthday: birthday) else {
            message = "Please add your full date of birth in Profile, then check both dates and try again."
            return
        }
        prepared = report
        showingReport = true
        message = nil
    }
}

struct ReportReaderView: View {
    @State private var model: WrittenReportModel
    @State private var showsPurchase = false
    @State private var confirmsUse = false
    @State private var exportURL: URL?
    @State private var exportError: String?

    init(prepared: any PreparedReport) { _model = State(initialValue: WrittenReportModel(prepared)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if model.owner == AuthService.shared.accountKey {
                    ReportReaderContent(document: model.document)
                    if model.checking { ProgressView("Checking your report…") }
                    if model.writing { ProgressView("Writing your report… This can take a couple of minutes.") }
                    if let notice = model.notice {
                        Text(notice).textStyle(.todayBody).foregroundStyle(.inkSecondary).accessibilityAddTraits(.updatesFrequently)
                    }
                    if let exportError { Text(exportError).textStyle(.todayBody).foregroundStyle(.red) }
                    actions
                } else {
                    ContentUnavailableView("Your account changed", systemImage: "person.crop.circle", description: Text("Return to the report list to continue with this account."))
                }
            }.padding(24)
        }
        .background(Color.canvas).tint(.gold).navigationTitle(model.prepared.kind.title).navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showsPurchase) {
            OneTimePurchaseView(product: model.prepared.kind.product) {
                Task { await model.checkStatus() }
            }
        }
        .confirmationDialog("Use one report for \(model.document.title)?", isPresented: $confirmsUse, titleVisibility: .visible) {
            Button("Use one report") { Task { await model.write(allowSpend: true) } }
        } message: {
            Text("This opens the full report for this couple. You can reopen the same couple without using another allowance.")
        }
        .task { await model.checkStatus() }
        .onDisappear { model.cancel() }
        .onChange(of: AuthService.shared.accountKey) { model.cancel(); exportURL = nil; showsPurchase = false; confirmsUse = false }
    }

    @ViewBuilder private var actions: some View {
        if !model.accountMatches {
            Text("Log in from Profile to open and keep the full report.").textStyle(.todayBody)
        } else if !model.checking && !model.writing {
            if model.canExport {
                if let exportURL {
                    ShareLink(item: exportURL) { Label("Share PDF", systemImage: "square.and.arrow.up") }
                        .frame(minHeight: 44)
                } else {
                    Button("Prepare PDF") {
                        do { exportURL = try ReportPDF.export(model.document, uid: model.owner) }
                        catch { exportError = "Couldn’t prepare the PDF. Please try again." }
                    }.frame(minHeight: 44)
                }
            } else if model.unlocked {
                if !model.writingLimitReached {
                    PrimaryPill("Try writing again") { Task { await model.write(allowSpend: false) } }
                } else {
                    Link("Contact support", destination: URL(string: "mailto:support@myorbitara.app")!).frame(minHeight: 44)
                }
            } else if !model.statusKnown {
                PrimaryPill("Check report status") { Task { await model.checkStatus() } }
            } else if model.prepared.kind != .compatibility {
                Text("The full reading").textStyle(.heroHeadline)
                Text(model.prepared.kind.product.detail).textStyle(.todayBody).foregroundStyle(.inkSecondary)
                PrimaryPill("Unlock \(model.prepared.kind.title)") { showsPurchase = true }
                Text("One-time purchase. No subscription.").textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            } else if let available = AccountState.shared.compatibilityReportsAvailable, available > 0 {
                Text("\(available) report\(available == 1 ? "" : "s") available").textStyle(.todayCaption)
                PrimaryPill("Open the full report") { confirmsUse = true }
            } else {
                Text("The pages ahead").textStyle(.heroHeadline)
                Text("Attraction, feelings, how you talk, love, friction and repair, the long run, things to do together, questions and a closing letter.")
                    .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                PrimaryPill("Get one report") { showsPurchase = true }
                Text("One purchase for one couple. Pro doesn’t include report allowances.").textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            }
            Button("Check status and purchases") {
                Task {
                    _ = await PurchaseService.shared.checkProduct(model.prepared.kind.product)
                    await model.checkStatus()
                }
            }.frame(minHeight: 44)
        }
    }
}

struct ArchivedReportView: View {
    let entry: ReportArchive.Entry
    @State private var exportURL: URL?
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if AuthService.shared.isSignedIn && entry.uid == AuthService.shared.accountKey {
                    ReportReaderContent(document: entry.document)
                    if let exportURL { ShareLink(item: exportURL) { Label("Share PDF", systemImage: "square.and.arrow.up") } }
                    else {
                        Button("Prepare PDF") {
                            do { exportURL = try ReportPDF.export(entry.document, uid: entry.uid) }
                            catch { message = "Couldn’t prepare the PDF. Please try again." }
                        }.frame(minHeight: 44)
                    }
                    if let message { Text(message).textStyle(.todayBody) }
                } else { Text("Please return to the report list for your account.") }
            }.padding(24)
        }
        .background(Color.canvas).tint(.gold).navigationTitle("Saved report").navigationBarTitleDisplayMode(.inline)
        .onChange(of: AuthService.shared.accountKey) { exportURL = nil }
    }
}

private struct ReportReaderContent: View {
    let document: ReportDocument

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Eyebrow(document.eyebrow, color: .gold)
            Text(document.title).textStyle(.heroHeadline.size(38, lineHeight: 44)).accessibilityAddTraits(.isHeader)
            if let subject = document.subject, subject != document.title { Text(subject).textStyle(.todayReading) }
            Text(document.subtitle).textStyle(.todayReading).foregroundStyle(.inkSecondary)
            Text(document.dateLine).textStyle(.todayCaption).foregroundStyle(.inkMuted)
            ForEach(document.sections) { section in
                Divider().overlay(Color.hairline).padding(.vertical, 12)
                if let eyebrow = section.eyebrow { Eyebrow(eyebrow, color: .gold) }
                Text(section.title).textStyle(.heroHeadline).accessibilityAddTraits(.isHeader)
                if let subtitle = section.subtitle { Text(subtitle).textStyle(.todayCaption).foregroundStyle(.inkSecondary) }
                ForEach(Array(section.blocks.enumerated()), id: \.offset) { _, block in
                    switch block.kind {
                    case "paragraph":
                        Text(block.text ?? "").textStyle(block.italic == true ? .ritual : .todayReading)
                            .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    case "checklist":
                        if let title = block.title { Eyebrow(title, color: .inkMuted) }
                        ForEach(Array((block.items ?? []).enumerated()), id: \.offset) { _, item in
                            HStack(alignment: .top, spacing: 12) {
                                Text("•").accessibilityHidden(true)
                                Text(item).textSelection(.enabled)
                            }.textStyle(.todayBody)
                        }
                    case "table":
                        if let title = block.title { Text(title).textStyle(.todayCaption).foregroundStyle(.inkSecondary) }
                        ForEach(Array((block.rows ?? []).enumerated()), id: \.offset) { _, row in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(row.label).textStyle(.todayCaption).foregroundStyle(.inkMuted)
                                Text(row.value).textStyle(.todayBody)
                            }.accessibilityElement(children: .combine)
                        }
                    default: EmptyView()
                    }
                }
            }
            Divider().overlay(Color.hairline).padding(.top, 12)
            Text(document.frameNote).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            ForEach(Array(document.provenance.enumerated()), id: \.offset) { _, text in
                Text(text).textStyle(.todayCaption).foregroundStyle(.inkMuted)
            }
        }.foregroundStyle(.ink)
    }
}
