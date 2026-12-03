import SwiftUI

extension View {
    /// Reports whether this view is on the phone's screen, so a drawing starts when it is scrolled
    /// to and stops working when it is not (Android: rememberOnScreen).
    func onScreen(_ visible: Binding<Bool>) -> some View {
        background {
            GeometryReader { proxy in
                let frame = proxy.frame(in: .global)
                let screen = UIScreen.main.bounds
                let shows = frame.width > 0 && frame.maxY > screen.minY + 24 && frame.minY < screen.maxY - 24
                    && frame.maxX > screen.minX && frame.minX < screen.maxX
                Color.clear.onChange(of: shows, initial: true) { _, now in
                    if visible.wrappedValue != now { visible.wrappedValue = now }
                }
            }
        }
    }
}

extension OrbitaraMotion {
    /// Slow background movement: off for Reduce Motion and in Low Power Mode.
    static func ambient(reduced: Bool) -> Bool { !reduced && !ProcessInfo.processInfo.isLowPowerModeEnabled }

    /// 0 to 1 over [seconds], the same everywhere on the page.
    static func cycle(_ date: Date, seconds: Double) -> Double {
        (date.timeIntervalSinceReferenceDate / seconds).truncatingRemainder(dividingBy: 1)
    }
}
