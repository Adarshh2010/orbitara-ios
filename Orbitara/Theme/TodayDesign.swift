import SwiftUI

// Ports of the Android Today primitives (ui/home/today/TodayDesign.kt). Every screen builds from
// these. Colours are asset tokens (light and dark), never literals.

/// The one surface Home is built from: 28pt continuous corners, a hairline edge, one flat fill,
/// and depth only on light paper. No gradient fill and no glow.
struct TodayCard<Content: View>: View {
    private let padding: CGFloat
    private let content: Content

    init(padding: CGFloat = 22, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.todayCard, in: shape)
        .overlay(shape.strokeBorder(Color.hairline, lineWidth: 0.8))
        .shadow(color: .cardShadow, radius: 10, x: 0, y: 6)
    }
}

/// Gold tracked caps above a section (Android: TodayEyebrow).
struct Eyebrow: View {
    private let text: String
    private let color: Color

    init(_ text: String, color: Color = .gold) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text.uppercased())
            .textStyle(.eyebrow)
            .foregroundStyle(color)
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

/// The filled action (Android: TodayPrimaryPill): ivory on night, ink on parchment.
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
                .textStyle(.todayBody.size(15).weight(.semibold))
                .foregroundStyle(.primaryInk)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
                .frame(minHeight: 48)
                .background(.primaryFill, in: Capsule())
        }
        .buttonStyle(.orbitaraPress)
    }
}

/// The press feel shared by every tappable surface: a slight settle and a light tap.
struct OrbitaraPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

extension ButtonStyle where Self == OrbitaraPressStyle {
    static var orbitaraPress: OrbitaraPressStyle { OrbitaraPressStyle() }
}
