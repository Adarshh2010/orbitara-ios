import SwiftUI

/// Keep the planet and its position together, moving facts below the name at larger text sizes.
struct ChartPlacementRow: View {
    let planet: ChartSnapshot.Planet
    let locked: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    private var stacks: Bool { typeSize >= .xxLarge }

    var body: some View {
        let layout = stacks
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        layout {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(WesternSky.symbol(planet.name)).font(.system(size: 20)).frame(width: 26).accessibilityHidden(true)
                Text(WesternSky.displayName(planet.name)).textStyle(.todayBody.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                if planet.motion != nil { Mark(text: "Rx").accessibilityLabel("Retrograde") }
            }
            .layoutPriority(1)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: stacks ? .leading : .trailing, spacing: 2) {
                    Text(planet.sign).textStyle(.todayBody.size(15))
                    if let house = planet.house { Text("House \(house)").textStyle(.todayCaption) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: stacks ? .leading : .trailing)
                .foregroundStyle(.inkSecondary)
                if locked {
                    Image(systemName: "lock.fill").font(.system(size: 11)).foregroundStyle(.gold)
                        .accessibilityHidden(true)
                }
                Image(systemName: "chevron.right").font(.system(size: 11)).foregroundStyle(.inkMuted)
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(.ink)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
