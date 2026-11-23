import SwiftUI

struct ReadingSignPicker: View {
    let choice: DailyReadingChoice
    let loading: Bool
    let sunDate: String
    let onSelect: (String) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var guide: ReadingBasisGuideData?

    private var selection: Binding<String> {
        Binding(get: { loading ? choice.requested : choice.selected }, set: { basis in
            guard choice.options.first(where: { $0.basis == basis })?.sign != nil else { return }
            onSelect(basis)
        })
    }
    private var requestedLabel: String { choice.options.first { $0.basis == choice.requested }?.label ?? "Sun" }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if typeSize >= .xxLarge {
                Picker("Read for", selection: selection) { options }.pickerStyle(.menu).frame(minHeight: 44)
            } else {
                // Words over a gold rule, as on Android; the menu above serves the largest text sizes.
                WordTabs(
                    items: choice.options.map { option in
                        WordTabs.Item(id: option.basis, label: option.label, enabled: option.sign != nil,
                            spoken: option.sign.map { "Read for your \(option.label), \($0)" } ?? "\(option.label) reading unavailable without birth chart details")
                    },
                    selected: selection.wrappedValue,
                    onSelect: { selection.wrappedValue = $0 }
                )
            }
            if loading {
                ProgressView("Finding your \(requestedLabel) sign…").textStyle(.todayCaption)
            } else if let sign = choice.sign, let selected = choice.options.first(where: { $0.basis == choice.selected }) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(choice.selected == "SUN" ? "\(sign) Sun · \(sunDate)" : "\(selected.label) · \(sign)")
                        .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                    Spacer(minLength: 0)
                    Button { guide = DailyReadingChoiceBridge.guide(choice) } label: {
                        Image(systemName: "info.circle").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("About your \(selected.label) sign, \(sign)")
                }
            }
            if !loading, choice.requested != choice.selected {
                Text("Your \(requestedLabel) sign isn't available from your birth details. Showing your Sun reading for now.")
                    .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            }
        }
        .tint(.gold)
        .sheet(item: $guide) { ReadingBasisGuideSheet(guide: $0) }
        .onChange(of: choice.selected) { guide = nil }
        .onChange(of: choice.sign) { guide = nil }
        .onChange(of: loading) { if loading { guide = nil } }
    }

    @ViewBuilder private var options: some View {
        ForEach(choice.options) { option in
            Text(option.label).tag(option.basis).disabled(option.sign == nil)
                .accessibilityLabel(option.sign.map { "Read for your \(option.label), \($0)" } ?? "\(option.label) reading unavailable without birth chart details")
        }
    }
}

private struct ReadingBasisGuideSheet: View {
    let guide: ReadingBasisGuideData
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRouter.self) private var router
    @State private var path: [ExploreRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text(guide.title).textStyle(.editorialTitle.size(30, lineHeight: 36))
                        .foregroundStyle(.ink).accessibilityAddTraits(.isHeader)
                    ForEach(Array(guide.sections.enumerated()), id: \.offset) { _, section in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(section.title).textStyle(.todayBody.weight(.semibold)).foregroundStyle(.ink)
                                .accessibilityAddTraits(.isHeader)
                            Text(section.body).textStyle(.todayBody).foregroundStyle(.inkSecondary)
                        }
                    }
                    Hairline()
                    Text("Today's reading is shared by everyone reading for the same sign. Your daily picks and the one thing to do come from your Sun reading. Ask can use the personal chart details available for your question.")
                        .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                    NavigationLink("Sun, Moon and Rising: the full guide", value: ExploreRoute.read(guide.guideID))
                        .textStyle(.todayBody).frame(minHeight: 44)
                }
                .textSelection(.enabled).padding(24)
                .frame(maxWidth: 560, alignment: .leading).frame(maxWidth: .infinity)
            }
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle("Reading by your sign").navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: ExploreRoute.self) { route in
                if case .read(let id) = route {
                    ReadablePage(id: id, path: $path, onAsk: { question in dismiss(); router.ask(question) })
                }
            }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .tint(.gold)
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
    }
}
