import SwiftUI

/// Android's OrbitLoader: a planet on a tilted orbit, resting at 38° for Reduce Motion.
struct AskOrbitLoader: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppRouter.self) private var router

    var body: some View {
        TimelineView(.animation(paused: reduceMotion || scenePhase != .active || router.tab != .ask)) { timeline in
            let degrees = reduceMotion ? 38 : timeline.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: 2.4) / 2.4 * 360
            Canvas { context, size in
                let centre = CGPoint(x: size.width / 2, y: size.height / 2)
                let rx = size.width * 0.46
                let ry = rx * 0.31
                let stroke = max(1, size.width / 26)
                var orbit = context
                orbit.translateBy(x: centre.x, y: centre.y)
                orbit.rotate(by: .degrees(-26))
                orbit.stroke(Path(ellipseIn: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2)),
                             with: .color(.gold), lineWidth: stroke)
                let radians = degrees * .pi / 180
                let radius = stroke * 1.35
                orbit.fill(Path(ellipseIn: CGRect(x: rx * cos(radians) - radius, y: ry * sin(radians) - radius,
                                                 width: radius * 2, height: radius * 2)), with: .color(.gold))
                let ring = size.width * 0.23
                context.stroke(Path(ellipseIn: CGRect(x: centre.x - ring, y: centre.y - ring, width: ring * 2, height: ring * 2)),
                               with: .color(.gold), lineWidth: stroke)
            }
        }
        .frame(width: 32, height: 32)
        .accessibilityHidden(true)
    }
}
