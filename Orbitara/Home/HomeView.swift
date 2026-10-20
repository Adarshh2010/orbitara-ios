import OrbitaraCore
import SwiftUI

/// Home (Android: ui/home/TodayHomeScreen.kt). Until Today is ported, tonight's Moon from the
/// shared Kotlin engine, in a Today card.
struct HomeView: View {
    let profile: UserProfile
    @State private var moon: LocalMoonSky?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let moon {
                        TodayCard {
                            Eyebrow("Tonight's Moon")
                            Text(moon.phaseName)
                                .textStyle(.heroHeadline)
                                .foregroundStyle(.ink)
                                .padding(.top, 10)
                            Hairline()
                                .padding(.vertical, 16)
                            Text("Moon in \(moon.moonSignWestern) · \(moon.illuminatedPercent)% lit")
                                .textStyle(.todayBody)
                                .foregroundStyle(.inkSecondary)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle("Today")
        }
        .task {
            // Phase, sign and the lit fraction are the same everywhere on Earth at one instant,
            // so no location is needed for these. Rise, set and the tilt of the lit edge do
            // depend on place, and wait for location.
            moon = Sky.shared.moon(
                latitude: 0,
                longitude: 0,
                zoneId: TimeZone.current.identifier,
                epochMs: Int64(Date().timeIntervalSince1970 * 1000),
                placeLabel: ""
            )
        }
    }
}
