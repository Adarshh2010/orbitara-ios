import SwiftUI

/// Stand-in until the Today page is ported. A first run on the Simulator shows the
/// brand fonts, colour tokens and the real logo loading correctly.
struct RootView: View {
    var body: some View {
        ZStack {
            Color.canvas.ignoresSafeArea()

            VStack(spacing: 20) {
                Image(.orbitaraLogo)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 88)
                    .foregroundStyle(.ink)
                    .accessibilityHidden(true)

                Text("Orbitara")
                    .font(OrbitaraFont.serif(46))
                    .foregroundStyle(.ink)

                Hairline()
                    .frame(width: 120)

                Eyebrow("For iPhone")
            }
            .padding(.horizontal, 24)
        }
    }
}

#Preview {
    RootView()
}
