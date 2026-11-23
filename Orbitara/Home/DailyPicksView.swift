import SwiftUI

/// The shared Wear/Carry/Try/Not today picks, with native buttons for their explanations.
struct DailyPicksView: View {
    let picks: [DailyReadingViewData.Pick]
    let onExplain: (DailyReadingViewData.Explanation) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var labelWidth = 88.0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Hairline()
            ForEach(picks) { pick in
                if let explanation = pick.explanation {
                    Button { onExplain(explanation) } label: { row(pick) }
                        .buttonStyle(.orbitaraRowPress)
                        .accessibilityHint("Explains the weekday tradition behind this pick")
                } else {
                    row(pick).accessibilityElement(children: .combine)
                }
            }
            Hairline()
        }
    }

    private func row(_ pick: DailyReadingViewData.Pick) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 16))
        return layout {
            Text(pick.label).textStyle(.ritual.size(18, lineHeight: 24)).foregroundStyle(.gold)
                .frame(width: typeSize.isAccessibilitySize ? nil : labelWidth, alignment: .leading)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(pick.value).textStyle(.editorialTitle).foregroundStyle(.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if pick.explanation != nil {
                    Image(systemName: "info.circle").font(.caption).foregroundStyle(.inkMuted).accessibilityHidden(true)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 12).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct ReadingExplanationSheet: View {
    let explanation: DailyReadingViewData.Explanation
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(explanation.title).textStyle(.editorialTitle.size(28, lineHeight: 34))
                        .foregroundStyle(.ink).accessibilityAddTraits(.isHeader)
                    Text(explanation.body).textStyle(.todayBody).foregroundStyle(.inkSecondary).textSelection(.enabled)
                }
                .padding(24).frame(maxWidth: 560, alignment: .leading).frame(maxWidth: .infinity, alignment: .center)
            }
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle("About this reading").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .tint(.gold)
        }
        .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
    }
}
