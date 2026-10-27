import SwiftUI

/// Journal (Android: ui/journal/JournalScreen.kt): a page of entries that reads like a notebook,
/// a few plain ways to begin when it is empty, and a full page to write on with the day's question
/// above the words.
struct JournalView: View {
    @Environment(AppRouter.self) private var router
    @State private var store = JournalStore.shared
    @State private var composing: JournalEntry?
    @State private var chosenPrompt: String?
    @State private var toDelete: JournalEntry?
    @State private var deleteFailed = false
    @AppStorage("orbitara.journal.theme") private var themeKey = JournalTheme.yourDay.rawValue
    @State private var promptOffset = 0

    private var theme: JournalTheme { JournalTheme(rawValue: themeKey) ?? .yourDay }
    private var prompt: String { theme.question(on: .now, offset: promptOffset) }

    var body: some View {
        NavigationStack {
            List {
                if store.loadFailed {
                    loadError
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                } else {
                    daily
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 4, leading: 24, bottom: 28, trailing: 24))
                    pagesHeader
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 0, leading: 24, bottom: 4, trailing: 24))
                    if store.entries.isEmpty {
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
                    }

                    ForEach(store.entries) { entry in
                        JournalEntryRow(entry: entry,
                                        onEdit: { composing = entry },
                                        onDelete: { toDelete = entry },
                                        onTalk: { talk(about: entry) })
                            .listRowBackground(Color.clear)
                            .listRowSeparatorTint(Color.hairline)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button("Delete", systemImage: "trash", role: .destructive) { toDelete = entry }
                            }
                            .swipeActions(edge: .leading) {
                                if !entry.isSavedReading {
                                    Button("Edit", systemImage: "pencil") { composing = entry }
                                        .tint(.gold)
                                }
                            }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background {
                ZStack {
                    Color.canvas
                    EngravedSky(plate: SkyRotation.forSlot("journal_top"), placement: .headerEnd, intensity: 0.6)
                    LowerSky(plate: SkyRotation.forSlot("journal_foot", pool: SkyRotation.companions), intensity: 0.45)
                }
                .ignoresSafeArea()
            }
            .refreshable { store.reload() }
            .navigationTitle("Journal")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        newEntry(prompt: nil)
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .accessibilityLabel("New entry")
                }
            }
            .tint(.gold)
            .sensoryFeedback(.selection, trigger: composing?.id)
            .fullScreenCover(item: $composing) { entry in
                JournalComposer(entry: entry, isNew: !store.entries.contains { $0.id == entry.id })
            }
            .confirmationDialog("Delete this entry?", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                                titleVisibility: .visible, presenting: toDelete) { entry in
                Button("Delete", role: .destructive) {
                    do { try store.delete(entry.id) } catch { deleteFailed = true }
                }
            } message: { _ in
                Text("This cannot be undone.")
            }
            .alert("Couldn't delete the entry. Please try again.", isPresented: $deleteFailed) {
                Button("OK", role: .cancel) {}
            }
            .appliesNavigationInset()
        }
        .measuresNavigationInset()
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
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(.primaryFill, in: Capsule())
            }
            .buttonStyle(.orbitaraPress)
            .padding(.top, 22)
            Button("Another question") {
                withAnimation(.easeInOut(duration: 0.3)) { promptOffset += 1 }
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
            HStack(alignment: .firstTextBaseline) {
                Text("Your pages")
                    .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 27, lineHeight: 33, tracking: 0))
                    .foregroundStyle(.ink)
                Spacer()
                if !store.entries.isEmpty {
                    Text("\(store.entries.count) \(store.entries.count == 1 ? "entry" : "entries")")
                        .textStyle(.todayCaption.size(11))
                        .foregroundStyle(.inkSecondary)
                }
            }
            .padding(.top, 24)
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
        let question = prompt ?? JournalPrompts.forDate(.now)
        composing = JournalEntry(content: "", mood: .reflective, astrologicalContext: question)
    }

    /// "Talk it through": the entry goes to Ask as a question (Android: onAskAboutEntry).
    private func talk(about entry: JournalEntry) {
        let question = entry.isSavedReading
            ? "I saved this reading: \"\(entry.content)\". Help me reflect on it without treating the reading as verified facts."
            : "Here is something I wrote in my journal: \"\(entry.content)\". Help me reflect on it."
        router.send(question, topic: "Astrology")
    }
}

/// One entry: a hairline above, the date and mood, the question, the words, and a quiet link to
/// talk it through. No card around it.
private struct JournalEntryRow: View {
    let entry: JournalEntry
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onTalk: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(entry.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year().hour().minute()))
                    .textStyle(.todayCaption)
                    .foregroundStyle(.inkMuted)
                if !entry.isSavedReading {
                    Text("  ·  ").textStyle(.todayCaption).foregroundStyle(.inkMuted)
                    Eyebrow(entry.mood.label, color: Color.gold.opacity(0.85))
                }
                Spacer()
                Menu {
                    if !entry.isSavedReading {
                        Button("Edit", systemImage: "pencil", action: onEdit)
                    }
                    Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15))
                        .foregroundStyle(.inkMuted)
                        .frame(width: 36, height: 36)
                }
                .accessibilityLabel("Entry options")
            }
            .padding(.top, 8)
            if !entry.astrologicalContext.isEmpty {
                Text(entry.astrologicalContext)
                    .textStyle(.ritual.size(18, lineHeight: 25))
                    .foregroundStyle(.inkSecondary)
                    .padding(.bottom, 10)
            }
            Text(entry.content)
                .textStyle(.todayBody)
                .foregroundStyle(.ink)
                .textSelection(.enabled)
            Button(action: onTalk) {
                Text("Talk it through")
                    .textStyle(.todayCaption.weight(.medium))
                    .foregroundStyle(.gold)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
            .padding(.bottom, 4)
            ShareCardButton(input: ShareCardInput(kind: .journal, body: entry.content, date: entry.date.formatted(.dateTime.day().month(.wide).year())), title: "Share an excerpt")
                .textStyle(.todayCaption).foregroundStyle(.gold)
        }
        .contextMenu {
            if !entry.isSavedReading {
                Button("Edit", systemImage: "pencil", action: onEdit)
            }
            Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
        }
    }
}

/// A full page to write on: Cancel and Save at the top, the question above the words (tap it for
/// another), the mood as words, and the rest of the page for writing.
private struct JournalComposer: View {
    let isNew: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var entry: JournalEntry
    @State private var promptOffset = 0
    @State private var saving = false
    @State private var saveError: String?
    @State private var saved = false
    @FocusState private var writing: Bool

    init(entry: JournalEntry, isNew: Bool) {
        _entry = State(initialValue: entry)
        self.isNew = isNew
    }

    private var canSave: Bool { !saving && !entry.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel") { dismiss() }
                    .textStyle(.todayBody.size(16))
                    .foregroundStyle(.inkSecondary)
                    .disabled(saving)
                Spacer()
                Eyebrow(isNew ? Date.now.formatted(.dateTime.weekday(.abbreviated).day().month(.wide)) : "Your entry", color: .inkMuted)
                Spacer()
                Button(saving ? "Saving" : "Save", action: save)
                    .textStyle(.todayBody.size(16).weight(.semibold))
                    .foregroundStyle(canSave ? Color.gold : Color.inkMuted.opacity(0.5))
                    .disabled(!canSave)
            }
            .padding(.horizontal, 22)
            .frame(height: 56)
            Hairline()
            if let saveError {
                Text(saveError)
                    .textStyle(.todayCaption)
                    .foregroundStyle(.inkSecondary)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 10)
            }
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    guard isNew else { return }
                    promptOffset += 1
                    entry.astrologicalContext = JournalPrompts.forDate(.now, offset: promptOffset)
                } label: {
                    Text(entry.astrologicalContext.isEmpty ? "Your entry" : entry.astrologicalContext)
                        .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 30, lineHeight: 36, tracking: 0))
                        .foregroundStyle(.ink)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .accessibilityHint(isNew ? "Shows another question" : "")
                .sensoryFeedback(.selection, trigger: promptOffset)
                .padding(.top, 22)

                Eyebrow("Today's mood", color: .inkMuted)
                    .padding(.top, 20)
                MoodWords(selected: $entry.mood)
                    .padding(.top, 10)
                    .disabled(saving)
                Hairline()
                    .padding(.top, 18)
                TextField("", text: $entry.content, prompt: Text("Start writing").foregroundStyle(.inkMuted), axis: .vertical)
                    .textStyle(.todayReading.size(19, lineHeight: 31))
                    .foregroundStyle(.ink)
                    .tint(.gold)
                    .focused($writing)
                    .disabled(saving)
                    .padding(.top, 18)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            .padding(.horizontal, 24)
        }
        .background(Color.canvas.ignoresSafeArea())
        .onAppear { writing = true }
        .interactiveDismissDisabled(saving)
        .sensoryFeedback(.success, trigger: saved)
    }

    private func save() {
        guard canSave else { return }
        saving = true
        saveError = nil
        var final = entry
        final.content = entry.content.trimmingCharacters(in: .whitespacesAndNewlines)
        let created = !JournalStore.shared.entries.contains { $0.id == final.id }
        do {
            try JournalStore.shared.save(final)
            Telemetry.shared.record(.journalSaved(created: created))
            saved = true
            dismiss()
        } catch {
            saveError = "Couldn't save. Your words are still here. Try again."
            Telemetry.shared.report(.journal, .unavailable)
        }
        saving = false
    }
}

/// Five moods as words, not coloured chips: the chosen one in ink over a short gold rule.
private struct MoodWords: View {
    @Binding var selected: JournalMood

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 22) {
                ForEach(JournalMood.allCases, id: \.self) { mood in
                    let isSelected = mood == selected
                    Button {
                        withAnimation(.easeOut(duration: 0.22)) { selected = mood }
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
                    }
                    .buttonStyle(.plain)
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
