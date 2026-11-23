import SwiftUI

/// The illustrated day/night switch (Android: CompactCelestialSwitch in
/// ui/components/CelestialThemeSwitch.kt): an azure sky with clouds and sun by day, an indigo sky
/// with stars and a crescent by night, and a white orb that slides between them. Tap it or drag
/// the orb; the choice holds until the next 7:00 or 19:00 (see Appearance).
struct CelestialThemeSwitch: View {
    var width: CGFloat = 104
    var height: CGFloat = 38

    @Environment(Appearance.self) private var appearance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragProgress: CGFloat?

    private var progress: CGFloat { dragProgress ?? (appearance.isDark ? 1 : 0) }

    var body: some View {
        ZStack {
            Image(.celestialToggleDay)
                .resizable()
                .opacity(1 - progress)
            Image(.celestialToggleNight)
                .resizable()
                .opacity(progress)
            thumb
        }
        .frame(width: width, height: height)
        .clipShape(Capsule())
        .overlay(
            Capsule().strokeBorder(borderColor, lineWidth: 0.8)
        )
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
        .onTapGesture { set(dark: !appearance.isDark) }
        .gesture(drag)
        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 1), value: appearance.isDark)
        .sensoryFeedback(.impact(weight: .medium), trigger: appearance.isDark)
        .accessibilityElement()
        .accessibilityLabel("Appearance")
        .accessibilityValue(appearance.isDark ? "Night mode" : "Day mode")
        .accessibilityAddTraits(.isToggle)
        .accessibilityAction { set(dark: !appearance.isDark) }
    }

    private var thumb: some View {
        let padding = height * 0.08
        let diameter = height * 0.84
        let travel = width - diameter - padding * 2
        return ZStack {
            // The orb's soft light, then the orb.
            Circle()
                .fill(RadialGradient(
                    colors: [.white.opacity(0.72), .white.opacity(0.32), .white.opacity(0.09), .clear],
                    center: .center, startRadius: 0, endRadius: diameter * 0.84
                ))
                .frame(width: diameter * 1.68, height: diameter * 1.68)
            Circle()
                .fill(RadialGradient(
                    colors: [.white, Color(red: 0.957, green: 0.969, blue: 0.988)],
                    center: UnitPoint(x: 0.35, y: 0.35), startRadius: 0, endRadius: diameter / 2
                ))
                .frame(width: diameter, height: diameter)
        }
        .position(x: padding + diameter / 2 + travel * progress, y: height / 2)
    }

    private var borderColor: Color {
        // White by day, indigo by night, blended as the orb travels.
        Color(
            red: 1 - progress * (1 - 0x4C / 255.0),
            green: 1 - progress * (1 - 0x52 / 255.0),
            blue: 1 - progress * (1 - 0x82 / 255.0)
        ).opacity(0.40 + 0.10 * progress)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                let travel = width - height * 0.84 - height * 0.16
                guard travel > 0 else { return }
                let start: CGFloat = appearance.isDark ? 1 : 0
                dragProgress = min(max(start + value.translation.width / travel, 0), 1)
            }
            .onEnded { _ in
                let dark = (dragProgress ?? 0) >= 0.5
                dragProgress = nil
                if dark != appearance.isDark { set(dark: dark) }
            }
    }

    private func set(dark: Bool) {
        appearance.set(dark: dark)
    }
}
