import SwiftUI

/// The Pro seal: a filled gold rosette with a tick, beside a Pro reader's name (as on Android).
struct ProBadge: View {
    var size: CGFloat = 20

    var body: some View {
        ProSeal(size: size)
    }
}

/// Where to go from Today, as on Android: one engraved plate per place, framed by a hairline,
/// in a row that snaps plate by plate with the next plate showing at the edge. For free readers
/// one quiet line to Pro follows; a Pro reader is sold nothing here.
struct GoFurtherRow: View {
    let isPro: Bool
    @Environment(AppRouter.self) private var router
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .body) private var plate: CGFloat = 124
    @State private var showsPro = false
    @State private var coupons = CouponStore.shared

    private struct Place: Identifiable {
        let title: String
        let about: String
        let figure: String
        let link: AppLink
        var id: String { title }
    }

    private var places: [Place] {
        var list = [Place(title: "Your week", about: "See the next seven days in your chart", figure: "orion", link: .week),
                    Place(title: "Birth chart", about: "Sun, Moon and rising, read in full", figure: "cassiopeia", link: .birthChart)]
        let config = RemoteConfigStore.shared
        // The year, month by month: its free opening, then the full report to buy.
        if config.isEnabled("forecast2027") || AccountPresentation.shared.forecast2027Unlocked {
            list.append(Place(title: "Your 2027", about: "Your year, month by month", figure: "phoenix", link: .year2027))
        }
        if config.isEnabled("tarot") { list.append(Place(title: "Tarot", about: "One card or three", figure: "draco", link: .tarot)) }
        if config.isEnabled("compatibility") { list.append(Place(title: "Match", about: "Two birthdays, one honest reading", figure: "hounds", link: .compatibility)) }
        if config.isEnabled("palmistry") { list.append(Place(title: "Palmistry", about: "Your palm, read from a photo of your hand", figure: "hercules", link: .palm)) }
        list.append(Place(title: "Wellness", about: "Breathing, sound and your journal", figure: "dolphin", link: .explore))
        return list
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Go further")
                .textStyle(.editorialTitle.size(24, lineHeight: 30))
                .italic()
                .foregroundStyle(.ink)
                .accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 12) {
                    ForEach(places) { place in
                        Button { router.open(place.link) } label: { plateView(place) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(place.title). \(place.about)")
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 24)
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
            .padding(.horizontal, -24)

            if !isPro {
                VStack(spacing: 0) {
                    Hairline()
                    // In a new reader's first 48 hours, where the store offers NEW15, the row carries it
                    // and its live clock; for a reader whose Pro ended, COMEBACK10. A tap only opens
                    // Pro: the reader applies the coupon themself (Android: TodayProRow).
                    let coupon = coupons.entry
                    Button {
                        coupons.noteTap(coupon, source: "today")
                        showsPro = true
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Orbitara Pro").textStyle(.editorialTitle.size(21, lineHeight: 26)).foregroundStyle(.gold)
                                if let coupon { EntryCouponLines(coupon: coupon) }
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.gold)
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, 12)
                        .frame(minHeight: 56)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: coupon == nil ? .ignore : .combine)
                    .accessibilityLabel(coupon == nil ? "Orbitara Pro. Ten questions a day, Deep Readings and your full chart" : "Orbitara Pro")
                    Hairline()
                }
                .padding(.top, 2)
                .sheet(isPresented: $showsPro) { PaywallView(reason: .general) }
            }
        }
    }

    private func plateView(_ place: Place) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(spacing: 14) {
            FeatureEngraving(name: place.figure)
                .frame(height: min(plate * 0.68, 100))
            Text(place.title)
                .textStyle(.editorialTitle.size(16, lineHeight: 21))
                .foregroundStyle(.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 16)
        .frame(width: plate)
        .background(Color.ink.opacity(colorScheme == .dark ? 0.05 : 0.03), in: shape)
        .overlay(shape.strokeBorder(Color.hairline, lineWidth: 1))
        .contentShape(shape)
    }
}
