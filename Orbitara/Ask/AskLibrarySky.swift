import SwiftUI

/// The library’s faint sky is decorative and draws only while the sheet is active.
struct AskLibrarySky: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12, paused: reduceMotion || scenePhase != .active)) { timeline in
            let phase = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: 90) / 90 * 2 * Double.pi
            Canvas { context, size in
                let centre = CGPoint(x: size.width * 0.73, y: size.height * 0.44)
                let orbitOpacity = colorScheme == .dark ? 0.20 : 0.14
                for (index, tilt) in [-26.0, 16.0].enumerated() {
                    var orbit = context
                    orbit.translateBy(x: centre.x, y: centre.y)
                    orbit.rotate(by: .degrees(tilt + sin(phase) * (index == 0 ? 9 : -7)))
                    let radius = size.width * (index == 0 ? 0.48 : 0.35)
                    let height = radius * 0.31
                    orbit.stroke(Path(ellipseIn: CGRect(x: -radius, y: -height, width: radius * 2, height: height * 2)),
                                 with: .color(.gold.opacity(orbitOpacity)), lineWidth: 0.7)
                }
                let starOpacity = colorScheme == .dark ? 0.28 : 0.18
                for index in 0..<32 {
                    let x = size.width * Double((index * 53 + 19) % 97) / 97
                    let y = size.height * Double((index * 37 + 7) % 79) / 79 + sin(phase + Double(index)) * 2
                    let diameter = index.isMultiple(of: 7) ? 2.1 : 1.3
                    let twinkle = 0.7 + 0.3 * sin(phase + Double(index))
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: diameter, height: diameter)),
                                 with: .color(.inkMuted.opacity(starOpacity * twinkle)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
