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
    @State private var revealed = false

    var body: some View {
        ZStack {
            Color.canvas.ignoresSafeArea()
            if let facts {
                if revealed {
                    BigThreeRevealView(facts: facts, onComplete: onNext)
                        .transition(.opacity)
                } else {
                    ChartRevealFilm(facts: facts) {
                        withAnimation(.easeInOut(duration: 0.6)) { revealed = true }
                    }
                    .transition(.opacity)
                }
            }
        }
        .task(id: profile) { facts = Self.cast(profile) }
    }

    /// The chart is cast for local noon when the birth time is unknown, as Android does.
    private static func cast(_ profile: UserProfile) -> ChartRevealFacts {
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
        return ChartRevealFacts.make(profile: profile, chart: chart)
    }
}
