import SwiftUI

/// Journal (Android: ui/journal/JournalScreen.kt): a page of entries that reads like a notebook,
/// a few plain ways to begin when it is empty, and a full page to write on with the day's question
/// above the words.
struct JournalView: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var store = JournalStore.shared
    @State private var composing: JournalComposition?
    @State private var toDelete: JournalDeleteRequest?
    @State private var draftToDiscard: JournalDraftRequest?
    @State private var journalError: String?
    @State private var reading: JournalReaderRoute?
    @State private var spotlightID: String?
    @State private var pagesMode = PagesMode.spotlight
    @State private var pageFilter = JournalPagePolicy.Filter()
    @State private var listResetID = 0
    @State private var justSavedID: String?
    @State private var pendingReader: JournalDraftRequest?
    @AppStorage("orbitara.journal.theme") private var themeKey = JournalTheme.yourDay.rawValue
    @State private var promptOffset = 0

    private enum PagesMode: String, CaseIterable { case spotlight = "Spotlight", all = "All entries" }

    private var theme: JournalTheme { JournalTheme(rawValue: themeKey) ?? .yourDay }
    private var prompt: String { theme.question(on: .now, offset: promptOffset) }
    private var showingSavedReadings: Bool { pagesMode == .all && pageFilter.kind == .readings }

    var body: some View {
        let lease = ProfileStore.shared.lease
        NavigationStack {
            List {
                TabPageTitle("Journal") {
                    if AuthService.shared.isSignedIn {
                        Button { Task { await JournalCloudBridge.shared.refresh() } } label: {
                            Image(systemName: cloudSymbol).font(.system(size: 18)).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(cloudLabel)
                        .accessibilityHint("Checks for your saved pages on other devices and uploads pending changes")
                    }
                    Button {
                        newEntry(prompt: nil)
                    } label: {
                        Image(systemName: "square.and.pencil").font(.system(size: 19)).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("New entry")
                    .disabled(store.loadFailed)
                }
                .buttonStyle(.plain)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 4, leading: 24, bottom: 4, trailing: 14))
                if store.loadFailed {
                    loadError
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                } else {
                    if JournalCloudBridge.shared.phase(owner: AuthService.shared.accountKey) == .paused {
                        Text("Journal cloud sync is paused while account deletion is unfinished. You can finish deleting your account from Profile.")
                            .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                            .listRowBackground(Color.clear)
                    }
                    if !showingSavedReadings && store.hasNewDraft {
                        draftCard
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 8, leading: 24, bottom: 16, trailing: 24))
                    }
                    ForEach(showingSavedReadings ? [] : store.orphanedDraftIDs, id: \.self) { id in
                        Button {
                            open(originalID: id, prompt: "")
                        } label: {
                            Label("Recover an unfinished edit", systemImage: "square.and.pencil")
                                .textStyle(.todayBody).frame(minHeight: 44)
                        }
                        .listRowBackground(Color.clear)
                    }
                    if !showingSavedReadings {
                        daily
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 4, leading: 24, bottom: 28, trailing: 24))
                    }
                    pagesHeader
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 0, leading: 24, bottom: 4, trailing: 24))
                    if store.entries.isEmpty && !showingSavedReadings {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("A thought, a day, something to remember.")
                                .textStyle(.todayReading.size(21, lineHeight: 30))
                                .foregroundStyle(.inkSecondary)
                            Text("Your saved words will appear here.")
                                .textStyle(.todayCaption)
                                .foregroundStyle(.inkMuted)
                        }
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 8, leading: 24, bottom: 8, trailing: 24))
                    } else {
                        pagesPicker
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 4, leading: 24, bottom: 8, trailing: 24))
                        if pagesMode == .spotlight {
                            JournalSpotlight(entries: store.entries, selectedID: $spotlightID) {
                                openReader($0, lease: lease)
                            }
                            .id(lease)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 6, leading: 24, bottom: 12, trailing: 24))
                        } else {
                            allEntries(lease: lease)
                        }
                    }
                }
                PageEnd()
                    .padding(.top, 40)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .id(listResetID)
            .onChange(of: router.savedReadingsRequest, initial: true) {
                guard router.takeSavedReadingsRequest(for: ProfileStore.shared.lease) else { return }
                reading = nil
                pagesMode = .all
                pageFilter = .init(kind: .readings)
                listResetID += 1
            }
            .background {
                ZStack {
                    Color.canvas
                    EngravedSky(plate: SkyRotation.forSlot("journal_top"), placement: .headerEnd, intensity: 0.6)
                    LowerSky(plate: SkyRotation.forSlot("journal_foot", pool: SkyRotation.companions), intensity: 0.45)
                }
                .ignoresSafeArea()
            }
            .refreshable { store.reload(); await JournalCloudBridge.shared.refresh() }
            .navigationTitle("Journal")
            .toolbar(.hidden, for: .navigationBar)
            .tint(.gold)
            .sensoryFeedback(.selection, trigger: composing?.id)
            .fullScreenCover(item: $composing, onDismiss: showSavedPage) { session in
                JournalComposer(session: session) { id in
                    pendingReader = JournalDraftRequest(originalID: id, lease: session.lease)
                }
            }
            .navigationDestination(item: $reading) { route in
                JournalReader(initialID: route.id, justSavedID: justSavedID, lease: route.lease, filter: route.filter,
                    onEdit: { edit($0, lease: route.lease) },
                    onDelete: { requestDelete($0, lease: route.lease) },
                    onDiscardDraft: { requestDiscard($0.id, lease: route.lease) }, onTalk: { entry in
                        talk(about: entry, lease: route.lease)
                    })
                    .id(route)
            }
            .confirmationDialog("Delete this entry?", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                                titleVisibility: .visible, presenting: toDelete) { request in
                Button("Delete", role: .destructive) {
                    guard ProfileStore.shared.isCurrent(request.lease) else { return }
                    do { try store.delete(request.entry.id, expectedAccount: request.lease.owner) }
                    catch { journalError = "Couldn't delete the entry. Your saved words are still there. Please try again." }
                }
            } message: { _ in
                Text("This cannot be undone.")
            }
            .confirmationDialog("Discard this draft?", isPresented: Binding(get: { draftToDiscard != nil }, set: { if !$0 { draftToDiscard = nil } }),
                                titleVisibility: .visible, presenting: draftToDiscard) { request in
                Button("Discard draft", role: .destructive) {
                    guard ProfileStore.shared.isCurrent(request.lease) else { return }
                    do { try store.discardDraft(originalID: request.originalID, expectedAccount: request.lease.owner) }
                    catch { journalError = "Couldn't discard the draft. Please try again." }
                }
            } message: { request in
                Text(request.originalID == nil ? "This unfinished draft will be removed from this iPhone." : "Your saved entry will stay unchanged.")
            }
            .alert("Journal", isPresented: Binding(get: { journalError != nil }, set: { if !$0 { journalError = nil } })) {
                Button("OK", role: .cancel) { journalError = nil }
            } message: { Text(journalError ?? "Please try again.") }
            .task(id: lease) { store.reload() }
            .task(id: AppRouter.shared.journalPrompt) {
                guard let prompt = AppRouter.shared.journalPrompt else { return }
                AppRouter.shared.journalPrompt = nil
                newEntry(prompt: prompt)
            }
            .onChange(of: lease) {
                composing = nil; reading = nil; pendingReader = nil; justSavedID = nil
                spotlightID = nil; pagesMode = .spotlight; pageFilter = .init()
                toDelete = nil; draftToDiscard = nil; journalError = nil
            }
            .appliesNavigationInset()
        }
        .measuresNavigationInset()
        .fullPageNavigation(reading != nil || composing != nil)
    }

    private var pagesPicker: some View {
        let picker = Picker("Journal view", selection: $pagesMode) {
            ForEach(PagesMode.allCases, id: \.self) { mode in
                Text(mode.rawValue).tag(mode)
            }
        }
        return Group {
            if dynamicTypeSize >= .xxLarge { picker.pickerStyle(.menu) }
            else { picker.pickerStyle(.segmented) }
        }
        .frame(minHeight: 44, alignment: .leading)
    }

    @ViewBuilder private func allEntries(lease: ProfileSessionLease) -> some View {
        let matches = pageFilter.entries(in: store.entries)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.inkMuted).accessibilityHidden(true)
                TextField("Search journal", text: $pageFilter.query)
                    .textStyle(.todayBody)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                if !pageFilter.query.isEmpty {
                    Button { pageFilter.query = "" } label: {
                        Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                    }.accessibilityLabel("Clear journal search")
                }
            }
            .frame(minHeight: 48).padding(.horizontal, 12)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 12))
            Picker("Entry type", selection: $pageFilter.kind) {
                ForEach(JournalPagePolicy.EntryKind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.menu).frame(minHeight: 44, alignment: .leading)
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 2, leading: 24, bottom: 6, trailing: 24))

        if matches.isEmpty {
            Text(pageFilter.kind == .readings && pageFilter.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                 ? "When you save an answer in Ask, it appears here."
                 : "No entries match your search.")
                .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
        }
        ForEach(matches) { entry in
            JournalEntryRow(entry: entry, hasDraft: store.hasDraft(for: entry.id),
                            onRead: { openReader(entry, lease: lease, filter: pageFilter) },
                            onEdit: { edit(entry, lease: lease) },
                            onDelete: { requestDelete(entry, lease: lease) },
                            onDiscardDraft: { requestDiscard(entry.id, lease: lease) },
                            onTalk: { talk(about: entry, lease: lease) })
                .listRowBackground(Color.clear)
                .listRowSeparatorTint(Color.hairline)
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button("Delete", systemImage: "trash", role: .destructive) { requestDelete(entry, lease: lease) }
                }
                .swipeActions(edge: .leading) {
                    if !entry.isSavedReading {
                        Button("Edit", systemImage: "pencil") { edit(entry, lease: lease) }.tint(.gold)
                    }
                }
        }
    }

    /// Today's page (Android: JournalHome's daily prompt): the date, a theme to write in, one
    /// question that holds for the day, and the way in.
    private var daily: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .textStyle(.todayCaption)
                .foregroundStyle(.inkSecondary)
            ScrollView(.horizontal) {
                HStack(spacing: 22) {
                    ForEach(JournalTheme.allCases) { choice in
                        Button {
                            themeKey = choice.rawValue
                            promptOffset = 0
                        } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                Text(choice.label)
                                    .textStyle(.todayCaption.size(13))
                                    .foregroundStyle(choice == theme ? Color.ink : Color.inkSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Rectangle().fill(choice == theme ? Color.gold : .clear).frame(width: 24, height: 1)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(choice == theme ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
            .padding(.top, 12)
            .sensoryFeedback(.selection, trigger: themeKey)
            Text(theme.invitation)
                .textStyle(.todayCaption)
                .foregroundStyle(.inkSecondary)
                .padding(.top, 14)
            Text(prompt)
                .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 30, lineHeight: 36, tracking: -0.2))
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
                .id(prompt)
                .transition(.opacity)
            Button {
                newEntry(prompt: prompt)
            } label: {
                Text("Write an entry")
                    .textStyle(.todayBody.size(15).weight(.semibold))
                    .foregroundStyle(.primaryInk)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(.primaryFill, in: Capsule())
            }
            .buttonStyle(.orbitaraPress)
            .padding(.top, 22)
            Button("Another question") {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { promptOffset += 1 }
            }
            .textStyle(.todayCaption.size(13))
            .foregroundStyle(.gold)
            .frame(minHeight: 44)
            .buttonStyle(.plain)
        }
    }

    private var pagesHeader: some View {
        VStack(spacing: 0) {
            Hairline()
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
            layout {
                Text("Your pages")
                    .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 27, lineHeight: 33, tracking: 0))
                    .foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
                if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                if !store.entries.isEmpty {
                    Text("\(store.entries.count) \(store.entries.count == 1 ? "entry" : "entries")")
                        .textStyle(.todayCaption.size(11))
                        .foregroundStyle(.inkSecondary)
                }
            }
            .padding(.top, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var loadError: some View {
        VStack(spacing: 12) {
            Text("Your journal couldn't open")
                .textStyle(.heroHeadline.size(26, lineHeight: 32))
                .foregroundStyle(.ink)
            Text("Your saved words haven't been removed. Try again after unlocking your iPhone.")
                .textStyle(.todayBody)
                .foregroundStyle(.inkSecondary)
                .multilineTextAlignment(.center)
            PrimaryPill("Try again") { store.reload() }
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private func newEntry(prompt: String?) {
        open(originalID: nil, prompt: prompt ?? JournalPrompts.forDate(.now))
    }
    private var cloudSymbol: String {
        switch JournalCloudBridge.shared.phase(owner: AuthService.shared.accountKey) {
        case .syncing: "arrow.triangle.2.circlepath.icloud"
        case .waiting: "icloud.slash"
        case .paused: "icloud.slash"
        case .current: store.pendingSyncCount == 0 ? "checkmark.icloud" : "icloud.and.arrow.up"
        case .idle: "icloud"
        }
    }
    private var cloudLabel: String {
        switch JournalCloudBridge.shared.phase(owner: AuthService.shared.accountKey) {
        case .syncing: "Journal cloud sync in progress"
        case .waiting: "Journal saved on this iPhone. Retry cloud sync"
        case .paused: "Journal cloud sync paused while account deletion is unfinished"
        case .current: store.pendingSyncCount == 0 ? "Journal cloud sync is up to date. Check again" : "Journal changes waiting to sync"
        case .idle: "Sync journal with your account"
        }
    }
    private func openReader(_ entry: JournalEntry, lease: ProfileSessionLease, filter: JournalPagePolicy.Filter = .init()) {
        guard router.tab == .journal, ProfileStore.shared.isCurrent(lease),
              store.entries.contains(where: { $0.id == entry.id }) else { return }
        justSavedID = nil
        reading = JournalReaderRoute(id: entry.id, lease: lease, filter: filter)
    }

    private func edit(_ entry: JournalEntry, lease: ProfileSessionLease) {
        guard ProfileStore.shared.isCurrent(lease), router.tab == .journal else { return }
        open(originalID: entry.id, prompt: entry.astrologicalContext)
    }
    private func open(originalID: String?, prompt: String) {
        let lease = ProfileStore.shared.lease
        do {
            let draft = try store.openDraft(originalID: originalID, prompt: prompt, expectedAccount: lease.owner)
            composing = JournalComposition(draft: draft, lease: lease)
        }
        catch JournalStore.Failure.entryChanged {
            journalError = "This entry changed. Discard its old draft to begin again from the saved page."
        } catch { journalError = "Couldn't open your draft. Your saved pages haven't been removed. Please try again after unlocking your iPhone." }
    }
    private func requestDelete(_ entry: JournalEntry, lease: ProfileSessionLease) {
        guard ProfileStore.shared.isCurrent(lease), router.tab == .journal else { return }
        toDelete = JournalDeleteRequest(entry: entry, lease: lease)
    }
    private func requestDiscard(_ originalID: String?, lease: ProfileSessionLease) {
        guard ProfileStore.shared.isCurrent(lease), router.tab == .journal else { return }
        draftToDiscard = JournalDraftRequest(originalID: originalID, lease: lease)
    }
    private func showSavedPage() {
        defer { pendingReader = nil }
        guard let request = pendingReader, ProfileStore.shared.isCurrent(request.lease), router.tab == .journal,
              let id = request.originalID, store.entries.contains(where: { $0.id == id }) else { return }
        justSavedID = id
        reading = JournalReaderRoute(id: id, lease: request.lease)
    }
    private var draftCard: some View {
        let lease = ProfileStore.shared.lease
        return TodayCard(padding: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Button { newEntry(prompt: nil) } label: {
                    Label("Continue your draft", systemImage: "square.and.pencil")
                        .textStyle(.todayBody.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Text("Your unfinished words are saved on this iPhone.")
                    .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                Button("Discard draft", role: .destructive) { requestDiscard(nil, lease: lease) }
                    .frame(minHeight: 44)
            }
        }
    }

    private func talk(about entry: JournalEntry, lease: ProfileSessionLease) {
        guard ProfileStore.shared.isCurrent(lease), router.tab == .journal,
              let current = store.entries.first(where: { $0.id == entry.id }) else { return }
        reading = nil
        router.askDraft(JournalPagePolicy.reflectionDraft(current.content, savedReading: current.isSavedReading))
    }
}

/// One entry: a hairline above, the date and mood, the question, the words, and a quiet link to
/// talk it through. No card around it.
private struct JournalEntryRow: View {
    let entry: JournalEntry
    let hasDraft: Bool
    let onRead: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onDiscardDraft: () -> Void
    let onTalk: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var dateLabel: String {
        entry.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year().hour().minute())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                let metadata = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                    : AnyLayout(HStackLayout(spacing: 0))
                metadata {
                    Text(dateLabel)
                        .textStyle(.todayCaption)
                        .foregroundStyle(.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    if !dynamicTypeSize.isAccessibilitySize {
                        Text("  ·  ").textStyle(.todayCaption).foregroundStyle(.inkMuted)
                            .accessibilityHidden(true)
                    }
                    Eyebrow(entry.isSavedReading ? "Saved reading" : entry.mood.label, color: Color.gold.opacity(0.85))
                }
                .accessibilityElement(children: .combine)
                Spacer()
                Menu {
                    Button("Read entry", systemImage: "book", action: onRead)
                    if !entry.isSavedReading {
                        Button(hasDraft ? "Resume editing" : "Edit", systemImage: "pencil", action: onEdit)
                        if hasDraft { Button("Discard draft", role: .destructive, action: onDiscardDraft) }
                    }
                    Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15))
                        .foregroundStyle(.inkMuted)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Entry options for \(dateLabel)")
            }
            .padding(.top, 8)
            Button(action: onRead) {
                VStack(alignment: .leading, spacing: 10) {
                    if !entry.astrologicalContext.isEmpty {
                        Text(entry.astrologicalContext)
                            .textStyle(.ritual.size(18, lineHeight: 25)).foregroundStyle(.inkSecondary).lineLimit(2)
                    }
                    Text(entry.content).textStyle(.todayBody).foregroundStyle(.ink).lineLimit(4)
                    Label("Read entry", systemImage: "book").textStyle(.todayCaption).foregroundStyle(.gold)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Read entry from \(dateLabel)")
            .accessibilityValue(String(entry.content.prefix(240)))
            .accessibilityHint("Opens the full entry")
            Button(action: onTalk) {
                Text(entry.isSavedReading ? "Ask a follow-up" : "Talk it through")
                    .textStyle(.todayCaption.weight(.medium))
                    .foregroundStyle(.gold)
                    .padding(.vertical, 6)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens an editable draft in Ask")
            .padding(.top, 8)
            .padding(.bottom, 4)
            ShareCardButton(input: ShareCardInput(kind: .journal, body: entry.content, date: entry.date.formatted(.dateTime.day().month(.wide).year())), title: "Share an excerpt")
                .textStyle(.todayCaption).foregroundStyle(.gold)
        }
        .contextMenu {
            Button("Read entry", systemImage: "book", action: onRead)
            if !entry.isSavedReading {
                Button("Edit", systemImage: "pencil", action: onEdit)
            }
            Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
        }
    }
}

private struct JournalReaderRoute: Hashable {
    let id: String
    let lease: ProfileSessionLease
    var filter = JournalPagePolicy.Filter()
}

private struct JournalComposition: Identifiable {
    let draft: JournalStore.Draft
    let lease: ProfileSessionLease
    var id: String { draft.entry.id }
}
private struct JournalDeleteRequest: Identifiable {
    let entry: JournalEntry
    let lease: ProfileSessionLease
    var id: String { entry.id }
}
private struct JournalDraftRequest: Identifiable {
    let originalID: String?
    let lease: ProfileSessionLease
    var id: String { originalID ?? "new" }
}

/// A native writing page: Done keeps a private draft, Save publishes the entry, and explicit
/// Discard removes the draft. The prompt, moods and growing editor share one scrolling area.
private struct JournalComposer: View {
    private let original: JournalEntry?
    private let lease: ProfileSessionLease
    private var owner: String { lease.owner }
    private var ownsSession: Bool { ProfileStore.shared.isCurrent(lease) }
    let onSaved: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var entry: JournalEntry
    @State private var promptOffset = 0
    @State private var saving = false
    @State private var saveError: String?
    @State private var saved = false
    @State private var finished = false
    @State private var draftSaved = false
    @State private var confirmsDiscard = false
    @FocusState private var writing: Bool
    @AccessibilityFocusState private var saveErrorFocused: Bool

    init(session: JournalComposition, onSaved: @escaping (String) -> Void) {
        _entry = State(initialValue: session.draft.entry)
        original = session.draft.original; lease = session.lease; self.onSaved = onSaved
    }
    private var isNew: Bool { original == nil }
    private var blank: Bool { entry.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var conflicted: Bool {
        guard let original else { return false }
        return JournalStore.shared.entries.first { $0.id == original.id } != original
    }
    private var canSave: Bool { ownsSession && !saving && !finished && !blank && !conflicted }
    private var draft: JournalStore.Draft { JournalStore.Draft(entry: entry, original: original) }
    private var wordCount: Int { entry.content.split(whereSeparator: \.isWhitespace).count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Eyebrow(isNew ? entry.date.formatted(.dateTime.weekday(.abbreviated).day().month(.wide)) : "Your entry", color: .inkMuted)
                    if let saveError {
                        Text(saveError).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                            .padding(.top, 14).accessibilityFocused($saveErrorFocused)
                    }
                    if conflicted {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("The saved page changed while you were writing. Keep both by saving your draft as a new page.")
                                .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                            Button("Save as a new page", action: saveCopy)
                                .frame(minHeight: 44).disabled(saving || blank)
                        }
                        .padding(.top, 14)
                    }
                    Text(entry.astrologicalContext.isEmpty ? "What's on your mind?" : entry.astrologicalContext)
                        .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 30, lineHeight: 36, tracking: 0))
                        .foregroundStyle(.ink).fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader).padding(.top, 22)
                    if isNew && blank {
                        let layout = dynamicTypeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 20))
                        layout {
                            Button {
                                promptOffset += 1
                                entry.astrologicalContext = JournalPrompts.forDate(.now, offset: promptOffset)
                            } label: {
                                Text("Another prompt").frame(minHeight: 44).contentShape(Rectangle())
                            }
                            Button { entry.astrologicalContext = "" } label: {
                                Text("Write freely").frame(minHeight: 44).contentShape(Rectangle())
                            }
                        }
                        .buttonStyle(.plain).textStyle(.todayCaption).foregroundStyle(.gold)
                        .padding(.top, 10).disabled(saving)
                    }
                    Eyebrow("Today's mood", color: .inkMuted).padding(.top, 20)
                    MoodWords(selected: $entry.mood).padding(.top, 10).disabled(saving)
                    Hairline().padding(.top, 18)
                    TextField("", text: $entry.content, prompt: Text("Start writing").foregroundStyle(.inkMuted), axis: .vertical)
                        .textStyle(.todayReading.size(19, lineHeight: 31)).foregroundStyle(.ink).tint(.gold)
                        .focused($writing).disabled(saving).accessibilityLabel("Journal entry")
                        .padding(.top, 18).frame(minHeight: 200, alignment: .top)
                    VStack(alignment: .leading, spacing: 8) {
                        Label(blank ? "Just for you" : draftSaved ? "Private draft saved" : "Saving your words",
                              systemImage: draftSaved && !blank ? "checkmark" : "lock")
                        Text("\(wordCount) \(wordCount == 1 ? "word" : "words")")
                    }
                    .textStyle(.todayCaption).foregroundStyle(.inkSecondary).padding(.top, 20)
                    if !blank || JournalStore.shared.hasDraft(for: original?.id) {
                        Button("Discard draft", role: .destructive) { confirmsDiscard = true }
                            .frame(minHeight: 44).padding(.top, 12).disabled(saving)
                    }
                }
                .padding(24).frame(maxWidth: 720, alignment: .leading).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively).background(Color.canvas.ignoresSafeArea())
            .navigationTitle(isNew ? "New entry" : "Edit entry").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done", action: keepAndClose).disabled(saving)
                        .accessibilityLabel("Keep draft and close")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Saving" : "Save", action: save).fontWeight(.semibold).disabled(!canSave)
                }
            }
            .tint(.gold)
        }
        .onAppear { writing = true }
        .interactiveDismissDisabled(!finished)
        .sensoryFeedback(.success, trigger: saved)
        .onChange(of: saveError) { _, value in saveErrorFocused = value != nil }
        .onChange(of: ProfileStore.shared.lease) { finished = true; dismiss() }
        .task(id: entry) {
            draftSaved = false
            do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
            guard !Task.isCancelled, !finished, !saving, ownsSession else { return }
            _ = persistDraft()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active && !finished { _ = persistDraft() }
        }
        .onDisappear {
            if !finished && ownsSession { _ = persistDraft() }
        }
        .confirmationDialog("Discard this draft?", isPresented: $confirmsDiscard, titleVisibility: .visible) {
            Button("Discard draft", role: .destructive) {
                guard ownsSession else { return }
                do {
                    try JournalStore.shared.discardDraft(originalID: original?.id, expectedAccount: owner)
                    finished = true; dismiss()
                } catch { saveError = "Couldn't discard the draft. Your words are still here. Please try again." }
            }
            Button("Keep writing", role: .cancel) {}
        } message: {
            Text(isNew ? "This unfinished draft will be removed from this iPhone." : "Your saved entry will stay unchanged.")
        }
    }
    private func persistDraft() -> Bool {
        guard ownsSession else { return false }
        do {
            try JournalStore.shared.saveDraft(draft, expectedAccount: owner)
            draftSaved = true; saveError = nil
            return true
        } catch {
            saveError = "Your draft couldn't be saved yet. Keep this page open and try again."
            return false
        }
    }
    private func keepAndClose() {
        guard !saving, !finished else { return }
        saving = true
        defer { saving = false }
        guard persistDraft() else { return }
        finished = true; dismiss()
    }
    private func save() {
        guard canSave else { return }
        saving = true; saveError = nil
        defer { saving = false }
        do {
            try JournalStore.shared.saveWritten(draft, expectedAccount: owner)
            finished = true; saved = true
            Telemetry.shared.record(.journalSaved(created: isNew), owner: owner)
            onSaved(entry.id); dismiss()
        } catch JournalStore.Failure.entryChanged {
            saveError = "This saved entry changed. Your draft hasn't replaced it. Close this page and review the saved entry."
        } catch {
            saveError = "Couldn't save. Your words are still here. Try again."
            Telemetry.shared.report(.journal, .unavailable, owner: owner)
        }
    }
    private func saveCopy() {
        guard !saving, !finished, !blank, ownsSession else { return }
        saving = true
        defer { saving = false }
        do {
            let copy = try JournalStore.shared.saveCopy(draft, expectedAccount: owner)
            finished = true; saved = true
            Telemetry.shared.record(.journalSaved(created: true), owner: owner)
            onSaved(copy.id); dismiss()
        } catch { saveError = "Couldn't save a new page. Your words are still here. Please try again." }
    }
}

/// Five moods as words, not coloured chips: the chosen one in ink over a short gold rule.
private struct MoodWords: View {
    @Binding var selected: JournalMood
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 22) {
                ForEach(JournalMood.allCases, id: \.self) { mood in
                    let isSelected = mood == selected
                    Button {
                        withAnimation(OrbitaraMotion.animation(.quick, reduced: reduceMotion)) { selected = mood }
                    } label: {
                        VStack(spacing: 4) {
                            Text(mood.label)
                                .textStyle(OrbitaraTextStyle(face: .serif, weight: isSelected ? .medium : .light, size: 20, lineHeight: 24, tracking: 0))
                                .foregroundStyle(isSelected ? Color.ink : Color.inkMuted)
                            Rectangle()
                                .fill(Color.gold)
                                .frame(width: isSelected ? 24 : 0, height: 1)
                        }
                        .padding(.vertical, 6)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.orbitaraRowPress)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .sensoryFeedback(.selection, trigger: isSelected)
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

/// Small, concrete questions that make a blank page easy to start (Android: JournalPrompts, the
/// same list and the same day count, so both phones ask the same question on the same day).
enum JournalPrompts {
    static let all = [
        "What stayed with you today?",
        "What made you smile, even for a second?",
        "What took more out of you than you expected?",
        "Who did you think about today, and why?",
        "What is one thing you handled well?",
        "What would you like tomorrow to feel like?",
        "What surprised you today?",
        "What are you quietly proud of right now?",
        "What is on your mind that you haven't said out loud?",
        "What did you need today that you didn't get?",
        "What small thing are you grateful for?",
        "Where did you feel most like yourself today?",
        "What are you ready to let go of?",
        "What conversation keeps replaying in your head?",
    ]

    /// The question for [date]: stable for the whole day, different from yesterday's.
    static func forDate(_ date: Date, offset: Int = 0) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let start = calendar.date(from: DateComponents(year: 2024, month: 1, day: 1)) ?? .distantPast
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: date)).day ?? 0
        let count = all.count
        return all[(((days + offset) % count) + count) % count]
    }
}
