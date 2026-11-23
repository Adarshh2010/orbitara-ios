import OrbitaraCore
import SwiftUI

/// The chart step (Android: ui/onboarding/CosmicProfileBuildingScreen.kt): the reader's chart is
/// cast on the phone by the shared engine, the reveal film works out where their sky stood with
/// the real numbers, and the Big Three follows. Nothing on screen is invented: every value is the
/// birth moment's own.
struct ChartBuildingView: View {
    let profile: UserProfile
    let onNext: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var facts: ChartRevealFacts?
    @State private var focusLine: ReaderFocus.Line?
    @State private var revealed = false
    @State private var failed = false
    @State private var attempt = 0
    @State private var reviewOpportunity: ReviewOpportunity?

    var body: some View {
        ZStack {
            Color.canvas.ignoresSafeArea()
            if failed {
                VStack(spacing: 16) {
                    Text("Your chart couldn’t be prepared").textStyle(.heroHeadline)
                    Text("Go back to check your birth details, or continue and open your chart from Profile.")
                        .textStyle(.todayBody)
                    Button("Try again") { attempt += 1 }.frame(minHeight: 44)
                    Button("Continue without a chart", action: onNext).frame(minHeight: 44)
                }
                .multilineTextAlignment(.center)
                .padding(28)
            } else if let facts {
                if revealed {
                    BigThreeRevealView(facts: facts, onComplete: onNext, focusLine: focusLine)
                        .transition(reduceMotion ? .identity : .opacity)
                } else {
                    ChartRevealFilm(facts: facts) {
                        withAnimation(OrbitaraMotion.animation(.deliberate, reduced: reduceMotion)) { revealed = true }
                    }
                    .transition(reduceMotion ? .identity : .opacity)
                }
            }
        }
        // The reader's Big Three has landed: onboarding's satisfying moment, so the place to ask
        // for a rating (the shared rules keep it to once a version, never as the app first opens).
        .task(id: revealed) {
            guard revealed else { return }
            do { try await Task.sleep(for: .seconds(2.5)) } catch { return }
            reviewOpportunity = ReviewOpportunity(owner: AuthService.shared.accountKey, trigger: "chart_reveal")
        }
        .quietReviewOpportunity($reviewOpportunity) { revealed }
        .task(id: attempt) {
            failed = false
            facts = nil
            revealed = false
            guard let cast = Self.cast(profile) else { failed = true; return }
            facts = cast.facts
            focusLine = cast.focus
        }
    }

    /// The chart is cast for local noon when the birth time is unknown, as Android does. The same
    /// chart gives the line for what the reader said is on their mind.
    private static func cast(_ profile: UserProfile) -> (facts: ChartRevealFacts, focus: ReaderFocus.Line?)? {
        guard profile.hasValidBirthDate, let year = Int32(profile.birthYear), !profile.mayAddBirthPlace,
              let zone = profile.timeZoneId, let latitude = profile.latitude, let longitude = profile.longitude,
              let chart = Sky.shared.castNatal(
                year: year,
                month: Int32(profile.birthMonth),
                day: Int32(profile.birthDay),
                time24: profile.mayAddBirthTime ? "12:00" : profile.birthTime,
                zoneId: zone,
                latitude: latitude,
                longitude: longitude
              ) else { return nil }
        let facts = ChartRevealFacts.make(profile: profile, chart: chart)
        return (facts, facts.exactMoment ? ReaderFocus.line(profile: profile, chart: chart) : nil)
    }
}
