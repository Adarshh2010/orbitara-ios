import SwiftUI
import UIKit

// The tab bar (and Ask's composer above it) is space SwiftUI reserves outside each tab's
// NavigationStack. SwiftUI does not pass that space into the UIKit navigation controller inside
// the stack, so its pages, pushed or not, would lay out as if the screen ended at the bottom edge:
// a page's own bottom bar slid under the dock, and the last rows of a list could not scroll clear
// of it. These two modifiers measure the space outside the stack and give it to the navigation
// controller, so each page ends above any visible bar. When a full page hides the tab bar, the
// measured extra inset drops back to zero; the home indicator keeps its normal system space.

private struct NavigationBottomInsetKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    fileprivate var navigationBottomInset: CGFloat {
        get { self[NavigationBottomInsetKey.self] }
        set { self[NavigationBottomInsetKey.self] = newValue }
    }
}

extension View {
    /// On a tab's NavigationStack: reads how much of the bottom is covered by what sits outside
    /// it. The keyboard is left out; the navigation controller already moves for that.
    func measuresNavigationInset() -> some View {
        GeometryReader { geo in
            self.environment(\.navigationBottomInset, geo.safeAreaInsets.bottom)
        }
        .ignoresSafeArea(.keyboard)
    }

    /// On the stack's root page: hands that space to the navigation controller.
    func appliesNavigationInset() -> some View {
        background(alignment: .topLeading) { NavigationInsetApplier().frame(width: 1, height: 1).allowsHitTesting(false).accessibilityHidden(true) }
    }
}

private struct NavigationInsetApplier: UIViewRepresentable {
    @Environment(\.navigationBottomInset) private var inset

    func makeUIView(context: Context) -> Probe {
        let probe = Probe()
        probe.isUserInteractionEnabled = false
        return probe
    }

    func updateUIView(_ probe: Probe, context: Context) {
        probe.inset = inset
        probe.apply()
    }

    /// A zero-size view in the stack's root page; once it is on screen it walks up to the page's
    /// navigation controller and sets the space.
    final class Probe: UIView {
        var inset: CGFloat = 0

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            DispatchQueue.main.async { [weak self] in self?.apply() }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        /// Only what lies above the home indicator is added; the system already reserves that.
        func apply() {
            var responder: UIResponder? = self
            var navigation: UINavigationController?
            while let current = responder {
                if let controller = current as? UIViewController, let found = controller as? UINavigationController ?? controller.navigationController {
                    navigation = found
                    break
                }
                responder = current.next
            }
            guard let navigation else { return }
            // The page may be pushed before the stack's first page is on screen (a deep link), so
            // the home indicator is read from whichever window is available.
            let window = navigation.view.window ?? UIApplication.shared.connectedScenes
                .compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
            guard let window else { return }
            let extra = max(0, inset - window.safeAreaInsets.bottom)
            if abs(navigation.additionalSafeAreaInsets.bottom - extra) > 0.5 {
                navigation.additionalSafeAreaInsets.bottom = extra
            }
        }
    }
}
