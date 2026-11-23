import StoreKit
import SwiftUI
import UIKit

/// A pending engagement moment expires on disappearance, tab/account changes or interruption.
/// No custom rating UI and no inference about whether StoreKit actually showed a dialog.
private struct ReviewOpportunityModifier: ViewModifier {
    @Binding var opportunity: ReviewOpportunity?
    let permitted: () -> Bool
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase
    @State private var surface = QuietPresentationSurface()

    func body(content: Content) -> some View {
        content.background(QuietPresentationProbe(surface: surface).frame(width: 0, height: 0).allowsHitTesting(false).accessibilityHidden(true))
            .task(id: opportunity) {
                guard let candidate = opportunity else { return }
                do { try await Task.sleep(for: .seconds(1.8)) } catch { return }
                guard opportunity == candidate else { return }
                opportunity = nil
                guard !Task.isCancelled, scenePhase == .active, permitted(), surface.available,
                      candidate.owner == AuthService.shared.accountKey, !PurchaseService.shared.checkoutInProgress,
                      EngagementStore.shared.claimReview(owner: candidate.owner, trigger: candidate.trigger) else { return }
                requestReview()
            }
            .onChange(of: AuthService.shared.accountKey) { opportunity = nil }
            .onChange(of: scenePhase) { if scenePhase != .active { opportunity = nil } }
            .onDisappear { opportunity = nil }
    }
}
extension View {
    func quietReviewOpportunity(_ opportunity: Binding<ReviewOpportunity?>, permitted: @escaping () -> Bool) -> some View {
        modifier(ReviewOpportunityModifier(opportunity: opportunity, permitted: permitted))
    }
}

@MainActor final class QuietPresentationSurface {
    weak var controller: UIViewController?
    var available: Bool {
        guard let controller, let window = controller.viewIfLoaded?.window, window.isKeyWindow,
              window.windowScene?.activationState == .foregroundActive else { return false }
        var current: UIViewController? = controller
        while let item = current {
            if item.presentedViewController != nil || item.isBeingDismissed || item.isBeingPresented { return false }
            current = item.parent
        }
        return true
    }
}
struct QuietPresentationProbe: UIViewControllerRepresentable {
    let surface: QuietPresentationSurface
    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController(); surface.controller = controller; return controller
    }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}

/// For a moment that is not tied to a view's lifetime (a kept Ask answer): asks StoreKit in the
/// active scene once the shared rules have already said yes.
@MainActor enum QuietReviewRequest {
    static func request() {
        guard let scene = UIApplication.shared.connectedScenes
            .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else { return }
        AppStore.requestReview(in: scene)
    }
}
