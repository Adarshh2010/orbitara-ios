import OrbitaraCore
import SwiftUI

/// The chart step (Android: ui/onboarding/CosmicProfileBuildingScreen.kt): the reader's chart is
/// cast on the phone by the shared engine, the reveal film works out where their sky stood with
/// the real numbers, and the Big Three follows. Nothing on screen is invented: every value is the
/// birth moment's own.
struct ChartBuildingView: View {
    let profile: UserProfile
    let onNext: () -> Void

    @State private var facts: ChartRevealFacts?
    @State private var focusLine: ReaderFocus.Line?
    @State private var revealed = false
    @State private var reviewOpportunity: ReviewOpportunity?

    var body: some View {
        ZStack {
            Color.canvas.ignoresSafeArea()
            if let facts {
                if revealed {
                    BigThreeRevealView(facts: facts, onComplete: onNext, focusLine: focusLine)
                        .transition(.opacity)
                } else {
                    ChartRevealFilm(facts: facts) {
                        withAnimation(.easeInOut(duration: 0.6)) { revealed = true }
                    }
                    .transition(.opacity)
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
        .task(id: profile) {
            let cast = Self.cast(profile)
            facts = cast.facts
            focusLine = cast.focus
        }
    }

    /// The chart is cast for local noon when the birth time is unknown, as Android does. The same
    /// chart gives the line for what the reader said is on their mind.
    private static func cast(_ profile: UserProfile) -> (facts: ChartRevealFacts, focus: ReaderFocus.Line?) {
        var chart: NatalChartData?
        if let year = Int32(profile.birthYear), (1 ... 12).contains(profile.birthMonth), (1 ... 31).contains(profile.birthDay) {
            chart = Sky.shared.castNatal(
                year: year,
                month: Int32(profile.birthMonth),
                day: Int32(profile.birthDay),
                time24: profile.birthTime.isEmpty ? "12:00" : profile.birthTime,
                zoneId: profile.timeZoneId ?? TimeZone.current.identifier,
                latitude: profile.latitude ?? 0,
                longitude: profile.longitude ?? 0
            )
        }
        return (ChartRevealFacts.make(profile: profile, chart: chart), ReaderFocus.line(profile: profile, chart: chart))
    }
}
