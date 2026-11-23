import SwiftUI

/// Shared timings for custom controls and content changes. System navigation and sheets
/// use their own SwiftUI transitions.
enum OrbitaraMotion {
    enum Pace: Double {
        case instant = 0.12
        case quick = 0.20
        case standard = 0.30
        case deliberate = 0.42
    }

    static func animation(_ pace: Pace, reduced: Bool) -> Animation? {
        reduced ? nil : .timingCurve(0.4, 0, 0.2, 1, duration: pace.rawValue)
    }

    static let revealRise: CGFloat = 12

    static func reveal(index: Int, reduced: Bool) -> Animation? {
        animation(.standard, reduced: reduced)?.delay(Double(min(5, max(0, index))) * 0.055)
    }
}

struct OrbitaraPressStyle: ButtonStyle {
    enum Treatment { case action, row, tab }

    let treatment: Treatment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let pressed = isEnabled && configuration.isPressed
        let scale: CGFloat = switch treatment {
        case .action: 0.97
        case .row: 1
        case .tab: 0.90
        }
        let opacity: Double = switch treatment {
        case .action: 0.88
        case .row: 0.60
        case .tab: reduceMotion ? 0.75 : 1
        }
        let animation: Animation? = if reduceMotion {
            nil
        } else if treatment == .row {
            pressed ? .easeOut(duration: 0.07) : .timingCurve(0.4, 0, 0.2, 1, duration: 0.24)
        } else {
            OrbitaraMotion.animation(.instant, reduced: false)
        }

        configuration.label
            .scaleEffect(pressed && !reduceMotion ? scale : 1)
            .opacity(pressed ? opacity : 1)
            .animation(animation, value: pressed)
            .animation(nil, value: reduceMotion)
            .sensoryFeedback(.impact(weight: .light), trigger: pressed) { _, newValue in
                treatment == .action && newValue
            }
    }
}

extension ButtonStyle where Self == OrbitaraPressStyle {
    static var orbitaraPress: OrbitaraPressStyle { OrbitaraPressStyle(treatment: .action) }
    static var orbitaraRowPress: OrbitaraPressStyle { OrbitaraPressStyle(treatment: .row) }
    static var orbitaraTabPress: OrbitaraPressStyle { OrbitaraPressStyle(treatment: .tab) }
}
