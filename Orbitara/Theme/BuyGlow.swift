import SwiftUI

/// What makes a buy button the one the eye lands on (Android: Modifier.buyGlow in PaywallKit.kt):
/// a soft gold halo that slowly breathes, and a band of light that crosses the button, then rests
/// a few seconds. Never a size change; under Reduce Motion the halo stays, still. For capsule
/// buttons.
struct BuyGlow: ViewModifier {
    var active: Bool = true
    var sweep: Bool = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        if !active {
            content
        } else {
            TimelineView(.animation(paused: reduceMotion || scenePhase != .active)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                // Breathes over 4.8 seconds; the band crosses in the first 1.5 of every 4.5.
                let breathe = reduceMotion ? 0.5 : (sin(t / 4.8 * 2 * .pi) + 1) / 2
                let band = t.truncatingRemainder(dividingBy: 4.5) / 4.5 * 3.6 - 0.6
                content
                    .overlay {
                        if sweep, !reduceMotion, band < 1.2 {
                            GeometryReader { geometry in
                                LinearGradient(colors: [.clear, .white.opacity(0.3), .clear], startPoint: .leading, endPoint: .trailing)
                                    .frame(width: geometry.size.width * 0.35)
                                    .offset(x: geometry.size.width * band)
                            }
                            .clipShape(Capsule())
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                        }
                    }
                    .shadow(color: Color.gold.opacity(0.3 + 0.35 * breathe), radius: 8 + 8 * breathe)
            }
        }
    }
}

extension View {
    /// The buy-button glow; see BuyGlow.
    func buyGlow(active: Bool = true, sweep: Bool = true) -> some View {
        modifier(BuyGlow(active: active, sweep: sweep))
    }
}
