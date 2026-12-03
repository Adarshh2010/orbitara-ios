import ImageIO
import SwiftUI

/// A real photograph of the sky across the whole width of a page, moving the way a camera does: a
/// slow push and drift. One per page, only where the picture means something (Android: SkyPhoto.kt).
/// [bleed] is the page's own side margin, so the picture reaches the screen's edges.
struct SkyPhoto: View {
    let name: String
    var height: CGFloat = 260
    var bleed: CGFloat = 24
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var photo: CGImage?
    @State private var drifting = false

    var body: some View {
        GeometryReader { proxy in
            let t: CGFloat = OrbitaraMotion.ambient(reduced: reduceMotion) ? (drifting ? 1 : 0) : 0.4
            if let photo {
                Image(decorative: photo, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .scaleEffect(1.10 + 0.12 * t)
                    .offset(x: (t - 0.5) * proxy.size.width * 0.06, y: (0.5 - t) * proxy.size.height * 0.05)
                    .transition(.opacity)
                    .onAppear {
                        guard OrbitaraMotion.ambient(reduced: reduceMotion) else { return }
                        withAnimation(.timingCurve(0.45, 0, 0.55, 1, duration: 26).repeatForever(autoreverses: true)) { drifting = true }
                    }
            }
        }
        .frame(height: height)
        .clipped()
        .padding(.horizontal, -bleed)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: name) {
            let loaded = await Self.load(name)
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 1.1)) { photo = loaded }
        }
    }

    @concurrent nonisolated private static func load(_ name: String) async -> CGImage? {
        guard let url = Bundle.main.url(forResource: "photo_\(name)", withExtension: "webp"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }
}
