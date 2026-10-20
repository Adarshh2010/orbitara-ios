import SwiftUI

// Ports of the Android Today primitives (ui/home/today/TodayDesign.kt). Every new
// screen builds from these, so both apps share one visual language.
// Colours are tokens from Assets.xcassets (light and dark), never literals.

/// Gold tracked caps above a section (Android: TodayEyebrow / OrbitaraEyebrow).
struct Eyebrow: View {
    private let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text.uppercased())
            .font(OrbitaraFont.sans(11, relativeTo: .caption))
            .tracking(1.8)
            .foregroundStyle(.gold)
    }
}

/// The thin rule between rows (Android: TodayHairline).
struct Hairline: View {
    var body: some View {
        Rectangle()
            .fill(.hairline)
            .frame(height: 0.8)
            .frame(maxWidth: .infinity)
    }
}

/// The filled action (Android: TodayPrimaryPill).
struct PrimaryPill: View {
    private let title: String
    private let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(OrbitaraFont.sans(15).weight(.semibold))
                .foregroundStyle(.primaryInk)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
                .frame(minHeight: 48)
                .background(.primaryFill, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
