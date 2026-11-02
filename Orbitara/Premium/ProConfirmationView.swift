import SwiftUI

/// Shown after a verified Pro purchase/restore, and explicitly from the authorised QA panel.
struct ProConfirmationView: View {
    let onContinue: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 64, weight: .light)).foregroundStyle(.gold)
                    .accessibilityHidden(true)
                Eyebrow("ORBITARA PRO", color: .gold)
                Text("Your whole sky is open.")
                    .textStyle(.heroHeadline.size(42, lineHeight: 48)).foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text("Your Pro plan is active. Explore deeper readings, the three-card Tarot spread and the rest of your sky.")
                    .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                Text("You can manage your subscription at any time from Profile.")
                    .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                PrimaryPill("Continue exploring", action: onContinue)
            }
            .padding(28).padding(.top, 50).frame(maxWidth: 520, alignment: .leading).frame(maxWidth: .infinity)
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared || reduceMotion ? 0 : 10)
        }
        .background(Color.canvas.ignoresSafeArea()).interactiveDismissDisabled()
        .onAppear { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { appeared = true } }
    }
}
