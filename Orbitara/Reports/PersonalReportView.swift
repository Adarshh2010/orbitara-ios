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
                                ReportLibraryRow(entry: entry, showsKind: false)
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

struct ReportLibraryView: View {
    var kind: ReportKind? = nil
    @State private var saved: [ReportArchive.Entry] = []
    @State private var loadedLease: ProfileSessionLease?

    var body: some View {
        let account = AuthService.shared
        let lease = ProfileStore.shared.lease
        let signedIn = account.isSignedIn
        let visible = signedIn && loadedLease == lease ? saved : []
        List {
            if signedIn && loadedLease != lease {
                ProgressView("Loading saved reports…")
            } else if visible.isEmpty {
                ContentUnavailableView("No saved reports yet", systemImage: "books.vertical", description: Text("Completed reports are saved here for your account."))
            }
            ForEach(visible) { entry in
                ReportLibraryRow(entry: entry, showsKind: kind == nil).listRowBackground(Color.card)
            }
        }
        .scrollContentBackground(.hidden).background(Color.canvas).tint(.gold)
        .navigationTitle("Saved reports").navigationBarTitleDisplayMode(.inline)
        .task(id: lease) {
            guard signedIn else { saved = []; loadedLease = nil; return }
            let selectedKind = kind
            let entries = await Task.detached {
                ReportArchive.list(uid: lease.owner).filter { selectedKind == nil || $0.document.reportKind == selectedKind }
            }.value
            guard !Task.isCancelled, ProfileStore.shared.isCurrent(lease) else { return }
            saved = entries
            loadedLease = lease
        }
    }
}

private struct ReportLibraryRow: View {
    let entry: ReportArchive.Entry
    let showsKind: Bool

    private var headline: String {
        showsKind ? entry.document.reportKind.title : (entry.document.subject ?? entry.document.title)
    }

    var body: some View {
        NavigationLink { ArchivedReportView(entry: entry) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(headline).textStyle(.todayBody)
                if showsKind, let subject = entry.document.subject, subject != headline {
                    Text(subject).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                }
                Text(entry.document.dateLine).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            }
        }
    }
}
