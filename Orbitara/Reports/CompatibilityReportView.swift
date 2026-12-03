import SwiftUI

/// One-off matches and report previews share the same private entry form.
struct CompatibilityEntry: View {
    enum Mode { case match, report }

    let profile: UserProfile
    var mode: Mode = .report
    @State private var session = ProfileStore.shared.lease
    @State private var name = ""
    @State private var birthday = Self.initialDate
    @State private var confirmedDate: DateComponents?
    @State private var time: Date?
    @State private var place: BirthPlace?
    @State private var message: String?
    @State private var destination: Destination?
    @State private var showingResult = false
    @State private var saved: [ReportArchive.Entry] = []

    private enum Destination {
        case match(CompatibilityMatch)
        case report(PreparedCompatibilityReport)
    }

    private static var initialDate: Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: 1998, month: 6, day: 15)) ?? .now
    }

    private static var earliestBirthDate: Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: 1900, month: 1, day: 1)) ?? initialDate
    }

    private var ownsSession: Bool { ProfileStore.shared.isCurrent(session) }
    private var title: String { mode == .match ? "Compatibility" : "Compatibility reports" }
    private var birthDateLabel: String {
        let calendar = Calendar(identifier: .gregorian)
        let date = confirmedDate.flatMap { calendar.date(from: $0) } ?? birthday
        return date.formatted(Date.FormatStyle(date: .long, time: .omitted, calendar: calendar))
    }

    var body: some View {
        Group {
            if !ownsSession {
                ContentUnavailableView("Your account changed", systemImage: "person.crop.circle",
                    description: Text("Return to the previous page to start a new reading."))
            } else if mode == .match, CompatibilityMatch.readerSign(profile: profile) == nil {
                ContentUnavailableView("A birth date is needed", systemImage: "calendar",
                    description: Text("Compatibility uses your birth date and the date you enter for this reading."))
            } else {
                entryForm
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(mode == .match ? .large : .inline)
        .navigationDestination(isPresented: $showingResult) {
            if ownsSession, let destination {
                switch destination {
                case .match(let match):
                    CompatibilityMatchResult(match: match, session: session, onStartOver: reset)
                case .report(let report):
                    ReportReaderView(prepared: report)
                }
            }
        }
        .onAppear {
            refreshSaved()
            if mode == .match, ownsSession { Telemetry.shared.screen(.compatibility) }
        }
        .onChange(of: showingResult) { if !showingResult { destination = nil } }
        .onChange(of: ProfileStore.shared.lease) {
            reset()
            saved = []
        }
        .modifier(RemoteFeatureGate(key: "compatibility", title: title))
    }

    private var theirSign: String? {
        guard birthday != Self.initialDate || confirmedDate != nil else { return nil }
        let date = Calendar(identifier: .gregorian).dateComponents([.month, .day], from: birthday)
        guard let month = date.month, let day = date.day else { return nil }
        return SunSign.name(month: month, day: day)
    }

    private var entryForm: some View {
        Form {
            Section {
                if mode == .match, let sign = CompatibilityMatch.readerSign(profile: profile) {
                    // Their sign appears as soon as a birthday is chosen.
                    MatchPair(yourSign: sign, theirSign: theirSign)
                } else {
                    Text("The story of you two").textStyle(.heroHeadline)
                    Text("What pulls you two together, where you clash, and what keeps it going.")
                        .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                }
            }.listRowBackground(Color.clear)
            Section {
                TextField("Their name", text: $name).textInputAutocapitalization(.words).textContentType(.givenName)
                    .onChange(of: name) { message = nil }
                DatePicker("Their date of birth", selection: $birthday, in: Self.earliestBirthDate ... Date.now, displayedComponents: .date)
                    .environment(\.calendar, Calendar(identifier: .gregorian))
                    .datePickerStyle(.compact)
                    .onChange(of: birthday) { confirmedDate = nil; message = nil }
                Button {
                    confirmedDate = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: birthday)
                    message = nil
                } label: {
                    Label(confirmedDate != nil ? "Confirmed \(birthDateLabel)" : "Use \(birthDateLabel)",
                          systemImage: confirmedDate != nil ? "checkmark.circle.fill" : "calendar")
                }
                .disabled(confirmedDate != nil)
            } header: {
                Text(mode == .match ? "Who are you checking with?" : "Who is this report for?")
            } footer: {
                if mode == .match { Text("These details apply to this reading. Manage My person separately in Profile.") }
            }.listRowBackground(Color.card)
            OptionalBirthMomentSection(time: $time, place: $place)
                .listRowBackground(Color.card)
            Section {
                Button(mode == .match ? "Check compatibility" : "Read the free preview") { prepare() }
                    .disabled(confirmedDate == nil || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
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
    }

    private func refreshSaved() {
        saved = ownsSession && AuthService.shared.isSignedIn
            ? ReportArchive.list(uid: session.owner).filter { $0.document.reportKind == .compatibility }
            : []
    }

    private func prepare() {
        guard ownsSession, RemoteConfigStore.shared.isEnabled("compatibility"),
              let confirmedDate, let chosenDay = Calendar(identifier: .gregorian).date(from: confirmedDate) else { return }
        if let problem = YourPersonStore.validate(name: name, birthday: chosenDay) { message = problem; return }
        guard var subject = CompatibilitySubject(name: name, date: confirmedDate) else { return }
        subject.time = OptionalBirthMomentSection.time24(time)
        subject.place = place
        switch mode {
        case .match:
            guard let match = CompatibilityMatch(profile: profile, subject: subject) else { return }
            Telemetry.shared.record(.feature(.compatibility))
            destination = .match(match)
        case .report:
            guard let report = PreparedCompatibilityReport(profile: profile, subject: subject) else {
                message = "The full report needs both complete birth dates."
                return
            }
            destination = .report(report)
        }
        message = nil
        showingResult = true
    }

    private func reset() {
        showingResult = false
        destination = nil
        name = ""
        birthday = Self.initialDate
        confirmedDate = nil
        time = nil
        place = nil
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
        Group {
            if model.owner == AuthService.shared.accountKey {
                ReportReadingScroll(document: model.document) {
                    if model.checking { ProgressView("Checking your report…") }
                    if model.writing { ProgressView("Writing your report…") }
                    if let notice = model.notice {
                        Text(notice).textStyle(.todayBody).foregroundStyle(.inkSecondary).accessibilityAddTraits(.updatesFrequently)
                    }
                    if let exportError { Text(exportError).textStyle(.todayBody).foregroundStyle(.red) }
                    actions
                }
            } else {
                ContentUnavailableView("Your account changed", systemImage: "person.crop.circle", description: Text("Return to the report list to continue with this account."))
            }
        }
        .background(Color.canvas).tint(.gold).navigationTitle(model.prepared.kind.title).navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showsPurchase) {
            OneTimePurchaseView(product: model.prepared.kind.product) {
                Task {
                    await model.checkStatus()
                    // A report bought from this couple's page is for this couple: open it now
                    // rather than asking again (Android opens it straight after the purchase).
                    if model.prepared.kind == .compatibility, !model.unlocked, model.statusKnown {
                        await model.write(allowSpend: true)
                    }
                }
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
                if let inside = (model.prepared as? PreparedPersonalReport)?.yearInside, !inside.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        Eyebrow("Still to read")
                        Text("Know your year before it starts").textStyle(.heroHeadline.size(24, lineHeight: 30)).foregroundStyle(.ink).padding(.vertical, 12)
                        ForEach(inside, id: \.title) { item in
                            Hairline()
                            Text(item.title).textStyle(.todayBody.weight(.semibold)).foregroundStyle(.ink).padding(.top, 10)
                            Text(item.body).textStyle(.todayCaption).foregroundStyle(.inkSecondary).padding(.top, 2).padding(.bottom, 10)
                        }
                    }
                } else {
                    Text("The full reading").textStyle(.heroHeadline)
                    Text(model.prepared.kind.product.detail).textStyle(.todayBody).foregroundStyle(.inkSecondary)
                }
                PrimaryPill("Unlock \(model.prepared.kind.title)") { showsPurchase = true }.buyGlow()
                Text("One-time purchase. No subscription. The PDF comes to your email too.").textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                // One reader's words in the action area; never on the birth chart report (as on Android).
                if model.prepared.kind == .year2027 {
                    ReaderVoiceLine(topic: .year).padding(.top, 8)
                }
            } else if let available = AccountPresentation.shared.compatibilityReportsAvailable, available > 0 {
                Text("\(available) report\(available == 1 ? "" : "s") available").textStyle(.todayCaption)
                PrimaryPill("Open the full report") { confirmsUse = true }
            } else {
                Text("The pages ahead").textStyle(.heroHeadline)
                Text("The private patterns and intimacy in your love: chemistry, desire and what makes each of you feel wanted. Then attraction, feelings, how you talk, friction and repair, the long run, things to do together, questions and a closing letter.")
                    .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                PrimaryPill("Get one report") { showsPurchase = true }.buyGlow()
                Text("One-time purchase. The PDF comes to your email too.").textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                ReaderVoiceLine(topic: .love).padding(.top, 8)
            }
            Button("Restore purchase") {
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
        Group {
            if AuthService.shared.isSignedIn && entry.uid == AuthService.shared.accountKey {
                ReportReadingScroll(document: entry.document) {
                    if let exportURL { ShareLink(item: exportURL) { Label("Share PDF", systemImage: "square.and.arrow.up") } }
                    else {
                        Button("Prepare PDF") {
                            do { exportURL = try ReportPDF.export(entry.document, uid: entry.uid) }
                            catch { message = "Couldn’t prepare the PDF. Please try again." }
                        }.frame(minHeight: 44)
                    }
                    if let message { Text(message).textStyle(.todayBody) }
                }
            } else {
                Text("Please return to the report list for your account.")
            }
        }
        .background(Color.canvas).tint(.gold).navigationTitle("Saved report").navigationBarTitleDisplayMode(.inline)
        .onChange(of: AuthService.shared.accountKey) { exportURL = nil }
    }
}

private struct ReportReadingScroll<Actions: View>: View {
    let document: ReportDocument
    @ViewBuilder let actions: () -> Actions
    @State private var showsContents = false
    @State private var sectionToOpen: String?

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    ReportReaderContent(document: document) { showsContents = true }
                    actions()
                }.padding(24)
            }
            .sheet(isPresented: $showsContents, onDismiss: {
                guard let sectionToOpen else { return }
                reader.scrollTo(sectionToOpen, anchor: .top)
                self.sectionToOpen = nil
            }) {
                NavigationStack {
                    List(document.sections) { section in
                        Button(section.title) {
                            sectionToOpen = section.id
                            showsContents = false
                        }
                    }
                    .navigationTitle("Contents")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showsContents = false }
                        }
                    }
                }
            }
        }
    }
}

private struct ReportReaderContent: View {
    let document: ReportDocument
    let openContents: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Eyebrow(document.eyebrow, color: .gold)
            Text(document.title).textStyle(.heroHeadline.size(38, lineHeight: 44)).accessibilityAddTraits(.isHeader)
            if let subject = document.subject, subject != document.title { Text(subject).textStyle(.todayReading) }
            Text(document.subtitle).textStyle(.todayReading).foregroundStyle(.inkSecondary)
            Text(document.dateLine).textStyle(.todayCaption).foregroundStyle(.inkMuted)
            if document.sections.count > 1 {
                Button(action: openContents) {
                    Label("Contents", systemImage: "list.bullet")
                }.frame(minHeight: 44)
            }
            ForEach(document.sections) { section in
                VStack(alignment: .leading, spacing: 20) {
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
                }.id(section.id)
            }
            Divider().overlay(Color.hairline).padding(.top, 12)
            Text(document.frameNote).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            ForEach(Array(document.provenance.enumerated()), id: \.offset) { _, text in
                Text(text).textStyle(.todayCaption).foregroundStyle(.inkMuted)
            }
        }.foregroundStyle(.ink)
    }
}
