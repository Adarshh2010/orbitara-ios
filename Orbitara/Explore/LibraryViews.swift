import OrbitaraCore
import SwiftUI

private struct LibraryProfileKey: Equatable {
    let profile: UserProfile?
    var owner = AuthService.shared.accountKey
}

struct ReadablesIndex: View {
    @Binding var path: [ExploreRoute]
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var query = ""
    @State private var subject = ""
    @State private var kind: Readable.Kind?
    @State private var shelf = LibraryCatalog.Shelf.all
    @State private var filters = false
    @State private var dayKey = DailyHoroscopeService.dateKey()
    @State private var progress = LibraryProgressStore.shared
    @State private var chart = ChartPageModel.live()
    @State private var published = PublishedLibraryStore.shared
    private let shelves: [LibraryCatalog.Shelf] = [.all, .saved, .unread]

    var body: some View {
        let _ = published.revision
        let value = progress.value
        let owner = AuthService.shared.accountKey
        let catalogue = LibraryCatalog.shared.all()
        let kinds = Array(Set(catalogue.map(\.kind))).sorted { $0.ordinal < $1.ordinal }
        let results = LibraryCatalog.shared.browse(query: query, subject: subject, kind: kind, shelf: shelf, saved: value.saved, completed: value.completed)
        let discovery = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && subject.isEmpty && kind == nil && shelf == .all
        List {
            Section {
                Text("\(catalogue.count) reads. Your chart, real-life questions, and a place to begin.")
                    .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                if typeSize >= .xxLarge {
                    Picker("Shelf", selection: $shelf) { shelfOptions }.pickerStyle(.menu)
                } else {
                    WordTabs(items: shelves.map { WordTabs.Item(id: $0.label, label: $0.label) }, selected: shelf.label) { label in
                        if let chosen = shelves.first(where: { $0.label == label }) { shelf = chosen }
                    }
                }
                if !subject.isEmpty || kind != nil { Button("Clear filters", action: resetFilters) }
            }
            LibraryProgressNotice(store: progress)
            if discovery {
                if let id = value.resumeID, let page = Readables.shared.get(id: id) {
                    Section("Continue reading") { LibraryReadRow(page: page, owner: owner) }
                }
                let additions = PublishedLibraryBridge.editorialOrder.prefix(3).compactMap { Readables.shared.get(id: $0) }
                if !additions.isEmpty {
                    Section("Latest additions") {
                        ForEach(additions, id: \.id) { LibraryReadRow(page: $0, reason: $0.eyebrow, owner: owner) }
                    }
                }
                LibraryRecommendationRows(profile: ProfileStore.shared.profile,
                    chart: ProfileStore.shared.profile.flatMap { chart.current(for: $0) }, dayKey: dayKey, owner: owner)
                Section("Follow a thread") {
                    ForEach(LibraryCatalog.shared.paths, id: \.id) { route in
                        NavigationLink(value: ExploreRoute.readingPath(route.id)) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(route.title).textStyle(.editorialTitle.size(21, lineHeight: 27)).foregroundStyle(.ink)
                                Text(route.description_).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                                Text("\(route.ids.filter { value.completed.contains($0) }.count) of \(route.ids.count) read")
                                    .textStyle(.todayCaption).foregroundStyle(.gold)
                            }.padding(.vertical, 6)
                        }
                    }
                }
            }
            if results.isEmpty {
                Section {
                    ContentUnavailableView(shelf == .saved ? "Nothing saved yet" : "No matching reads",
                        systemImage: shelf == .saved ? "bookmark" : "magnifyingglass",
                        description: Text(shelf == .saved ? "Save a read and it waits here." : "Try another subject, category or a shorter search."))
                    Button("Show every read") { query = ""; shelf = .all; resetFilters() }
                }
            } else {
                ForEach(kinds, id: \.self) { category in
                    let matching = results.filter { $0.kind == category }
                    if !matching.isEmpty {
                        Section(category.label) {
                            ForEach(matching, id: \.id) { LibraryReadRow(page: $0, owner: owner) }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped).orbitaraList()
        .searchable(text: $query, prompt: "Search the library")
        .refreshable { await published.refresh(force: true) }
        .navigationTitle("The library").navigationBarTitleDisplayMode(.large)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Filter", systemImage: "line.3.horizontal.decrease") { filters = true } } }
        .sheet(isPresented: $filters) {
            LibraryFiltersView(subject: $subject, kind: $kind, kinds: kinds)
        }
        .task(id: LibraryProfileKey(profile: ProfileStore.shared.profile)) {
            progress.activate()
            if let profile = ProfileStore.shared.profile { await chart.load(profile) } else { chart.cancel() }
        }
        .onChange(of: AuthService.shared.accountKey) { query = ""; shelf = .all; resetFilters(); filters = false; progress.activate() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { dayKey = DailyHoroscopeService.dateKey() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in dayKey = DailyHoroscopeService.dateKey() }
    }
    @ViewBuilder private var shelfOptions: some View { ForEach(shelves, id: \.self) { Text($0.label).tag($0) } }
    private func resetFilters() { subject = ""; kind = nil }
}

private struct LibraryFiltersView: View {
    @Binding var subject: String
    @Binding var kind: Readable.Kind?
    let kinds: [Readable.Kind]
    @Environment(\.dismiss) private var dismiss
    private struct Subject: Identifiable { let id: String; let title: String }
    private var subjects: [Subject] {
        let values = LibraryCatalog.shared.subjects as? [String: String] ?? [:]
        return values.map { Subject(id: $0.key, title: $0.value) }.sorted { $0.id < $1.id }
    }
    var body: some View {
        NavigationStack {
            Form {
                Picker("Subject", selection: $subject) {
                    ForEach(subjects) { Text($0.title).tag($0.id) }
                }
                Picker("Category", selection: $kind) {
                    Text("All categories").tag(nil as Readable.Kind?)
                    ForEach(kinds, id: \.self) { Text($0.label).tag(Optional($0)) }
                }
                Button("Clear filters") { subject = ""; kind = nil }
            }
            .scrollContentBackground(.hidden).background(Color.canvas)
            .navigationTitle("Library filters").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }.tint(.gold).presentationDetents([.large])
    }
}

struct LibraryReadRow: View {
    let page: Readable
    var reason: String? = nil
    let owner: String
    @State private var progress = LibraryProgressStore.shared
    var body: some View {
        let value = progress.value
        NavigationLink(value: ExploreRoute.read(page.id)) {
            VStack(alignment: .leading, spacing: 5) {
                if let reason { Text(reason).textStyle(.todayCaption).foregroundStyle(.inkSecondary) }
                Text(page.title).textStyle(.editorialTitle.size(21, lineHeight: 27)).foregroundStyle(.ink)
                HStack(spacing: 12) {
                    Text("\(page.minutes) min read")
                    if value.saved.contains(page.id) { Label("Saved", systemImage: "bookmark.fill") }
                    if value.completed.contains(page.id) { Label("Read", systemImage: "checkmark") }
                }.textStyle(.todayCaption).foregroundStyle(.inkMuted)
            }.padding(.vertical, 6)
        }
        .swipeActions(edge: .trailing) { saveButton }
        .contextMenu { saveButton; completionButton }
        .accessibilityAction(named: value.saved.contains(page.id) ? "Remove saved read" : "Save for later") { progress.toggleSaved(page.id, owner: owner) }
    }
    private var saveButton: some View {
        Button(progress.value.saved.contains(page.id) ? "Remove saved read" : "Save for later", systemImage: "bookmark") {
            progress.toggleSaved(page.id, owner: owner)
        }.tint(.gold)
    }
    private var completionButton: some View {
        Button(progress.value.completed.contains(page.id) ? "Mark unread" : "Mark as read", systemImage: "checkmark") {
            progress.toggleCompleted(page.id, owner: owner)
        }
    }
}

struct LibraryProgressNotice: View {
    let store: LibraryProgressStore
    var body: some View {
        if store.loadFailed || store.writeFailed {
            Section {
                Text(store.loadFailed ? "Your saved library couldn't be opened. Your local copy is kept." : "We couldn't save that library change. Please try again.")
                    .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                Button("Retry saved library") { store.reload() }
            }
        }
    }
}

struct LibraryRecommendationRows: View {
    let profile: UserProfile?
    let chart: ChartSnapshot?
    let dayKey: String
    let owner: String
    @State private var progress = LibraryProgressStore.shared
    var body: some View {
        if let day = LibraryReadingPolicy.shared.dayNumber(date: dayKey)?.int64Value {
            let value = progress.value
            let placements = LibraryReadingBridge.placements(profile: profile, chart: chart)
            let picks = LibraryCatalog.shared.daily(day: day, focus: profile?.coreFocus ?? "",
                placements: placements,
                recent: LibraryReadingBridge.recent(value, day: day), completed: value.completed)
            Section("For today") {
                ForEach(picks, id: \.id) { pick in
                    if let page = Readables.shared.get(id: pick.id) { LibraryReadRow(page: page, reason: pick.reason, owner: owner) }
                }
            }
            let chartReads = LibraryCatalog.shared.personal(placements: placements).compactMap { Readables.shared.get(id: $0.id) }
            if !chartReads.isEmpty {
                Section("From your chart") {
                    ForEach(chartReads, id: \.id) { LibraryReadRow(page: $0, owner: owner) }
                }
            }
        }
    }
}

struct LibraryPathView: View {
    let id: String
    @State private var progress = LibraryProgressStore.shared
    var body: some View {
        if let route = LibraryCatalog.shared.paths.first(where: { $0.id == id }) {
            List {
                Section {
                    Text(route.description_).textStyle(.todayBody).foregroundStyle(.inkSecondary)
                    let done = route.ids.filter { progress.value.completed.contains($0) }.count
                    ProgressView(value: Double(done), total: Double(route.ids.count)) { Text("\(done) of \(route.ids.count) read") }
                        .tint(.gold)
                }
                LibraryProgressNotice(store: progress)
                Section {
                    ForEach(route.ids, id: \.self) { id in
                        if let page = Readables.shared.get(id: id) { LibraryReadRow(page: page, owner: AuthService.shared.accountKey) }
                    }
                }
            }
            .listStyle(.insetGrouped).orbitaraList().navigationTitle(route.title)
            .task(id: AuthService.shared.accountKey) { progress.activate() }
        } else { ContentUnavailableView("This path isn't available", systemImage: "books.vertical") }
    }
}

struct LibraryDiscoverySection: View {
    let profile: UserProfile
    let chart: ChartSnapshot?
    @Binding var path: [ExploreRoute]
    @Environment(\.scenePhase) private var scenePhase
    @State private var dayKey = DailyHoroscopeService.dateKey()
    @State private var progress = LibraryProgressStore.shared
    @State private var published = PublishedLibraryStore.shared
    var body: some View {
        let _ = published.revision
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle("Long reads")
            if let day = LibraryReadingPolicy.shared.dayNumber(date: dayKey)?.int64Value {
                let value = progress.value
                let picks = LibraryCatalog.shared.daily(day: day, focus: profile.coreFocus,
                    placements: LibraryReadingBridge.placements(profile: profile, chart: chart),
                    recent: LibraryReadingBridge.recent(value, day: day), completed: value.completed)
                ForEach(picks, id: \.id) { pick in
                    if let page = Readables.shared.get(id: pick.id) {
                        NavigationLink(value: ExploreRoute.read(pick.id)) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(pick.reason).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                                Text(page.title).textStyle(.editorialTitle.size(21, lineHeight: 27)).foregroundStyle(.ink)
                                Text("\(page.minutes) min read").textStyle(.todayCaption).foregroundStyle(.inkMuted)
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                        }
                        Hairline()
                    }
                }
            }
            NavigationLink("Browse the library", value: ExploreRoute.reads).textStyle(.todayBody).tint(.gold).frame(minHeight: 44)
        }
        .task(id: AuthService.shared.accountKey) { progress.activate() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { dayKey = DailyHoroscopeService.dateKey() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in dayKey = DailyHoroscopeService.dateKey() }
    }
}
