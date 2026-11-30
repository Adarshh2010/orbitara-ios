import SwiftUI

/// Shown after a verified Pro purchase/restore, and explicitly from the authorised QA panel.
struct ProConfirmationView: View {
    var continueTitle = "Continue exploring"
    let onContinue: () -> Void
    private static let lines = [
        "Up to \(ProBenefits.dailyQuestions) personal questions a day, read against your chart",
        "Your whole birth chart: every planet and all twelve houses",
        "Deep Readings, palm reading, three-card tarot and numerology",
        "Your full seven-day forecast",
        "On every device you sign in to",
    ]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    var body: some View {
        ScrollView {
            // The mark, an eyebrow, a serif headline, ticked lines and the app's own button, as
            // on Android's PremiumUnlockSuccess (no seal, no numbered card, no gold slab).
            VStack(alignment: .leading, spacing: 0) {
                Image("OrbitaraLogo").renderingMode(.template).resizable().scaledToFit()
                    .frame(width: 30, height: 30).foregroundStyle(.gold)
                    .accessibilityHidden(true)
                Eyebrow("Welcome to Orbitara Pro").padding(.top, 28)
                Text("The whole sky\nis open")
                    .textStyle(.heroHeadline.size(40, lineHeight: 44)).foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    .padding(.top, 12)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Self.lines, id: \.self) { line in
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.gold).frame(width: 18).padding(.top, 3)
                            Text(line).textStyle(.todayBody).foregroundStyle(.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 10)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.top, 22)
                Text("You can manage your subscription at any time from Profile.")
                    .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                    .padding(.top, 18)
            }
            .padding(28).padding(.top, 50).frame(maxWidth: 520, alignment: .leading).frame(maxWidth: .infinity)
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared || reduceMotion ? 0 : 10)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Hairline()
                ContinueButton(title: continueTitle, enabled: true, action: onContinue)
                    .frame(maxWidth: 520)
                    .padding(.horizontal, 24).padding(.vertical, 12)
            }
            .frame(maxWidth: .infinity)
            .background(Color.canvas.ignoresSafeArea(edges: .bottom))
        }
        .background(Color.canvas.ignoresSafeArea()).interactiveDismissDisabled()
        .onAppear { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { appeared = true } }
    }
}
