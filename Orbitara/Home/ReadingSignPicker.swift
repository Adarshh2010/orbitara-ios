import SwiftUI

struct ReadingSignPicker: View {
    let choice: DailyReadingChoice
    let loading: Bool
    let onSelect: (String) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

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
                Text("\(selected.label) · \(sign)").textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            }
            if !loading, choice.requested != choice.selected {
                Text("Your \(requestedLabel) sign isn't available from your birth details. Showing your Sun reading for now.")
                    .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            }
        }
        .tint(.gold)
    }

    @ViewBuilder private var options: some View {
        ForEach(choice.options) { option in
            Text(option.label).tag(option.basis).disabled(option.sign == nil)
                .accessibilityLabel(option.sign.map { "Read for your \(option.label), \($0)" } ?? "\(option.label) reading unavailable without birth chart details")
        }
    }
}
