import SwiftUI

/// A native reading page with swipe navigation and explicit accessible previous/next controls.
/// Content and actions follow Android's JournalSpotlight; native Back returns to the journal.
struct JournalReader: View {
    let justSavedID: String?
    let onEdit: (JournalEntry) -> Void
    let onDelete: (JournalEntry) -> Void
    let onDiscardDraft: (JournalEntry) -> Void
    let onTalk: (JournalEntry) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var store = JournalStore.shared
    @State private var selectedID: String
    @State private var owner = AuthService.shared.accountKey

    init(initialID: String, justSavedID: String?, onEdit: @escaping (JournalEntry) -> Void,
         onDelete: @escaping (JournalEntry) -> Void, onDiscardDraft: @escaping (JournalEntry) -> Void,
         onTalk: @escaping (JournalEntry) -> Void) {
        _selectedID = State(initialValue: initialID)
        self.justSavedID = justSavedID; self.onEdit = onEdit; self.onDelete = onDelete
        self.onDiscardDraft = onDiscardDraft; self.onTalk = onTalk
    }
    private var pages: [JournalEntry] { owner == AuthService.shared.accountKey ? store.entries : [] }
    private var index: Int { pages.firstIndex { $0.id == selectedID } ?? 0 }
    private var current: JournalEntry? { pages.first { $0.id == selectedID } ?? pages.first }

    var body: some View {
        VStack(spacing: 0) {
            if let current {
                TabView(selection: $selectedID) {
                    ForEach(pages) { entry in
                        JournalReaderPage(entry: entry, justSaved: entry.id == justSavedID)
                            .tag(entry.id)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                HStack(spacing: 16) {
                    Button { move(-1) } label: {
                        Image(systemName: "chevron.left").frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Previous entry").disabled(index == 0)
                    Text("\(index + 1) of \(pages.count)")
                        .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                        .frame(maxWidth: .infinity).multilineTextAlignment(.center)
                        .accessibilityLabel("Entry \(index + 1) of \(pages.count)")
                    Button { move(1) } label: {
                        Image(systemName: "chevron.right").frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Next entry").disabled(index >= pages.count - 1)
                }
                .padding(.horizontal, 24).padding(.vertical, 8)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            if !current.isSavedReading {
                                Button(store.hasDraft(for: current.id) ? "Resume editing" : "Edit this page", systemImage: "pencil") { onEdit(current) }
                                if store.hasDraft(for: current.id) {
                                    Button("Discard draft", role: .destructive) { onDiscardDraft(current) }
                                }
                            }
                            Button("Talk it through", systemImage: "bubble.left") { onTalk(current) }
                            Button("Delete entry", systemImage: "trash", role: .destructive) { onDelete(current) }
                        } label: {
                            Image(systemName: "ellipsis")
                        }
                        .accessibilityLabel("Entry actions")
                    }
                }
            } else {
                ContentUnavailableView("This entry is no longer here", systemImage: "book.closed")
            }
        }
        .background(Color.canvas.ignoresSafeArea()).tint(.gold)
        .navigationTitle("Your page").navigationBarTitleDisplayMode(.inline)
        .onChange(of: AuthService.shared.accountKey) { dismiss() }
        .onChange(of: store.entries.map(\.id)) { _, ids in
            if ids.isEmpty { dismiss() }
            else if !ids.contains(selectedID), let first = ids.first { selectedID = first }
        }
    }
    private func move(_ offset: Int) {
        let target = index + offset
        guard pages.indices.contains(target) else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { selectedID = pages[target].id }
    }
}

private struct JournalReaderPage: View {
    let entry: JournalEntry
    let justSaved: Bool
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(entry.date.formatted(.dateTime.day().month(.wide).year()))
                        .textStyle(.editorialTitle.size(28, lineHeight: 34)).foregroundStyle(.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(entry.date.formatted(.dateTime.weekday(.wide).hour().minute()))
                        .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                    if !entry.isSavedReading {
                        Label(entry.mood.label, systemImage: "heart")
                            .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                    }
                }
                if justSaved {
                    Label("A moment, kept.", systemImage: "checkmark.circle")
                        .textStyle(.todayCaption).foregroundStyle(.gold)
                }
                if !entry.astrologicalContext.isEmpty {
                    Text(entry.astrologicalContext).textStyle(.ritual.size(24, lineHeight: 31))
                        .foregroundStyle(.inkSecondary).fixedSize(horizontal: false, vertical: true)
                    Hairline()
                }
                Text(entry.content).textStyle(.todayReading.size(24, lineHeight: 36))
                    .foregroundStyle(.ink).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                Text(entry.isSavedReading ? "A reading you wanted to keep" : "Written by you. For you.")
                    .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                ShareCardButton(input: ShareCardInput(kind: .journal, body: entry.content,
                    date: entry.date.formatted(.dateTime.day().month(.wide).year())), title: "Make a share card")
                    .textStyle(.todayCaption).foregroundStyle(.gold)
                Text("Choose the words you want to share.").textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            }
            .padding(24).frame(maxWidth: 720, alignment: .leading).frame(maxWidth: .infinity)
        }
    }
}
