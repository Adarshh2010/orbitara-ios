import SwiftUI

/// A page-width preview with native scroll snapping and controls that also work with VoiceOver.
struct JournalSpotlight: View {
    let entries: [JournalEntry]
    @Binding var selectedID: String?
    let onRead: (JournalEntry) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var index: Int { entries.firstIndex { $0.id == selectedID } ?? 0 }
    private var usesSingleCard: Bool { typeSize >= .xxLarge }

    var body: some View {
        VStack(spacing: 6) {
            if usesSingleCard, entries.indices.contains(index) {
                card(entries[index])
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 12) {
                        ForEach(entries) { entry in
                            card(entry)
                                .containerRelativeFrame(.horizontal)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $selectedID)
            }
            if entries.count > 1 {
                HStack(spacing: 8) {
                    pageButton("chevron.left", label: "Previous preview", offset: -1)
                    Text("\(index + 1) of \(entries.count)")
                        .textStyle(.todayCaption)
                        .foregroundStyle(.inkSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("Preview \(index + 1) of \(entries.count)")
                    pageButton("chevron.right", label: "Next preview", offset: 1)
                }
                .buttonStyle(.plain)
            }
        }
        .onChange(of: entries.map(\.id), initial: true) { before, after in
            selectedID = JournalPagePolicy.selection(selectedID, before: before, after: after)
        }
    }

    private func card(_ entry: JournalEntry) -> some View {
        let date = entry.date.formatted(.dateTime.day().month(.wide).year())
        let label = entry.isSavedReading ? "Saved reading" : entry.mood.label
        return TodayCard(padding: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    onRead(entry)
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(date).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                        Eyebrow(label, color: .inkSecondary)
                        Text(entry.content)
                            .textStyle(.todayReading.size(22, lineHeight: 31))
                            .foregroundStyle(.ink)
                            .lineLimit(usesSingleCard ? 4 : 5, reservesSpace: !usesSingleCard)
                            .padding(.top, 6)
                        Label("Read this moment", systemImage: "book")
                            .textStyle(.todayCaption.weight(.semibold))
                            .foregroundStyle(.gold)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.orbitaraRowPress)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(entry.isSavedReading ? "Read saved reading from \(date)" : "Read entry from \(date)")
                .accessibilityValue(entry.isSavedReading ? String(entry.content.prefix(240)) : "\(label). \(entry.content.prefix(240))")
                HStack {
                    Spacer()
                    ShareCardButton(input: ShareCardInput(kind: .journal, body: entry.content, date: date),
                                    title: "Make a share card", iconOnly: true)
                }
            }
        }
    }

    private func pageButton(_ symbol: String, label: String, offset: Int) -> some View {
        let target = index + offset
        return Button {
            guard entries.indices.contains(target) else { return }
            withAnimation(OrbitaraMotion.animation(.standard, reduced: reduceMotion)) {
                selectedID = entries[target].id
            }
        } label: {
            Image(systemName: symbol)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .disabled(!entries.indices.contains(target))
    }
}
