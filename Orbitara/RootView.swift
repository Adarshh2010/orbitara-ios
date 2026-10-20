import OrbitaraCore
import SwiftUI

/// Stand-in until the Today page is ported: the brand type and tokens, and tonight's Moon from
/// the shared Kotlin engine, the same code the Android app runs.
struct RootView: View {
    @State private var moon: LocalMoonSky?

    var body: some View {
        ZStack {
            Color.canvas.ignoresSafeArea()

            VStack(spacing: 20) {
                Image(.orbitaraLogo)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 64)
                    .foregroundStyle(.ink)
                    .accessibilityHidden(true)

                Eyebrow("Tonight's Moon")

                if let moon {
                    Text(moon.phaseName)
                        .font(OrbitaraFont.serif(44))
                        .foregroundStyle(.ink)
                        .multilineTextAlignment(.center)

                    Hairline()
                        .frame(width: 120)

                    VStack(spacing: 6) {
                        Text("Moon in \(moon.moonSignWestern)")
                        Text("\(moon.illuminatedPercent)% lit")
                    }
                    .font(OrbitaraFont.sans(16))
                    .foregroundStyle(.inkSecondary)
                }
            }
            .padding(.horizontal, 24)
        }
        .task {
            // Phase, sign and the lit fraction are the same everywhere on Earth at one instant,
            // so no location is needed for these. Rise, set and the tilt of the lit edge do
            // depend on place, and stay unshown until the app asks for location.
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

#Preview {
    RootView()
}
