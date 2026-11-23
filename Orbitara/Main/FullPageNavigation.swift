import SwiftUI

/// Each retained tab reports its own navigation state. The containing tab view only uses the
/// selected tab's value, so a background tab's open reader cannot hide another tab's controls.
nonisolated struct FullPageNavigationKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

extension View {
    /// Report explicit navigation state, rather than changing global state in appear/disappear
    /// callbacks. SwiftUI updates the bound path for Back and interactive navigation as well.
    func fullPageNavigation(_ presented: Bool) -> some View {
        preference(key: FullPageNavigationKey.self, value: presented)
    }
}
