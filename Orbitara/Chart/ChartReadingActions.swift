import SwiftUI

/// Part of the scrolling chart section, so these actions never cover the wheel or its readers.
struct ChartReadingActions: View {
    let minutes: Int
    let ownsChart: Bool
    let onRead: () -> Void
    let onFullChart: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Button(action: onRead) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Read more about you")
                            .textStyle(.editorialTitle.size(22, lineHeight: 27)).foregroundStyle(.ink)
                        Text("Free reading, \(minutes) min")
                            .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(.gold).accessibilityHidden(true)
                }
                .frame(minHeight: 52).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens your free chart reading")

            PrimaryPill(ownsChart ? "Open your full chart" : "Unlock your full chart", action: onFullChart)
        }
        .padding(.vertical, 8)
    }
}
