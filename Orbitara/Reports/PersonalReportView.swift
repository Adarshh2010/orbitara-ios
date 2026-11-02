import SwiftUI

struct PersonalReportView: View {
    let profile: UserProfile
    let kind: ReportKind
    @State private var prepared: PreparedPersonalReport?
    @State private var loading = true
    @State private var retry = 0
    @State private var saved: [ReportArchive.Entry] = []

    var body: some View {
        Group {
            if let prepared {
                ReportReaderView(prepared: prepared)
            } else {
                List {
                    Section {
                        if loading { ProgressView(kind == .year2027 ? "Calculating your 2027 sky…" : "Calculating your birth chart…") }
                        else {
                            Text("Please add your full date of birth in Profile to prepare this report.").textStyle(.todayBody)
                            Button("Try again") { retry += 1 }
                        }
                    }.listRowBackground(Color.card)
                    if !saved.isEmpty {
                        Section("Saved reports") {
                            ForEach(saved) { entry in
                                NavigationLink { ArchivedReportView(entry: entry) } label: {
                                    VStack(alignment: .leading) {
                                        Text(entry.document.subject ?? entry.document.title)
                                        Text(entry.document.dateLine).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                                    }
                                }
                            }
                        }.listRowBackground(Color.card)
                    }
                }
                .scrollContentBackground(.hidden).background(Color.canvas)
            }
        }
        .tint(.gold).navigationTitle(kind.title).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { ReportLibraryView(kind: kind) } label: {
                    Label("Saved reports", systemImage: "books.vertical")
                }
            }
        }
        .task(id: retry) {
            loading = true
            saved = AuthService.shared.isSignedIn ? ReportArchive.list(uid: AuthService.shared.accountKey).filter { $0.document.reportKind == kind } : []
            let result = await PreparedPersonalReport.prepare(profile: profile, kind: kind)
            guard !Task.isCancelled else { return }
            prepared = result
            loading = false
        }
        .onChange(of: AuthService.shared.accountKey) { prepared = nil; saved = []; retry += 1 }
        .onChange(of: profile) { prepared = nil; retry += 1 }
        .modifier(RemoteFeatureGate(key: "forecast2027", title: "Your 2027",
            keepAccess: kind != .year2027 || AccountPresentation.shared.forecast2027Unlocked))
    }
}

private struct ReportLibraryView: View {
    let kind: ReportKind
    @State private var saved: [ReportArchive.Entry] = []
    var body: some View {
        List {
            if saved.isEmpty {
                ContentUnavailableView("No saved reports yet", systemImage: "books.vertical", description: Text("Completed reports are saved here for your account."))
            }
            ForEach(saved) { entry in
                NavigationLink { ArchivedReportView(entry: entry) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.document.subject ?? entry.document.title).textStyle(.todayBody)
                        Text(entry.document.dateLine).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                    }
                }.listRowBackground(Color.card)
            }
        }
        .scrollContentBackground(.hidden).background(Color.canvas).tint(.gold)
        .navigationTitle("Saved reports").navigationBarTitleDisplayMode(.inline)
        .task(id: AuthService.shared.accountKey) {
            saved = AuthService.shared.isSignedIn ? ReportArchive.list(uid: AuthService.shared.accountKey).filter { $0.document.reportKind == kind } : []
        }
    }
}
