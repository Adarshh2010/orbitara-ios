import CoreMotion
import SwiftUI

/// The night page's star field: real stars, moving with the phone (Android: GyroStarfield).
///
/// Every dot is a real star from the catalogue the engravings come from (the southern Milky Way
/// around Argo, about seven hundred stars), sized and lit by its true brightness, in three depths.
/// Tilting the phone slides the depths past each other by a few points, so the page reads as a
/// window onto a sky with distance in it. Onboarding only, night only, and still when Reduce
/// Motion is on.
struct GyroStarfield: View {
    var field: SkyPlate = .argo

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tilt = TiltSensor()

    var body: some View {
        ZStack {
            // Three depths: faint stars move least, bright ones most.
            ForEach(Array([(0, 0.30), (1, 0.62), (2, 1.0)].enumerated()), id: \.offset) { _, entry in
                let (layer, depth) = entry
                Canvas { context, size in draw(layer: layer, in: &context, size: size) }
                    .offset(x: reduceMotion ? 0 : tilt.x * 16 * depth, y: reduceMotion ? 0 : tilt.y * 16 * depth)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { if !reduceMotion { tilt.start() } }
        .onChange(of: reduceMotion) {
            if reduceMotion { tilt.stop() } else { tilt.start() }
        }
        .onDisappear { tilt.stop() }
    }

    private func draw(layer: Int, in context: inout GraphicsContext, size: CGSize) {
        guard let stars = SkyCharts.chart(field.rawValue)?.stars else { return }
        // Night only, so this resolves to the ivory ink.
        let ink = Color.skyInk
        // The chart is a square of sky 4.6 plate-widths across (-1.8...2.8); stretch it over the
        // longer side of the screen with room to spare for the tilt.
        let span = max(size.width, size.height) * 1.12
        let unit = span / 4.6
        let left = (size.width - span) / 2
        let top = (size.height - span) / 2
        for n in stride(from: 0, to: stars.count - 2, by: 3) {
            let m = CGFloat(stars[n + 2])
            let inLayer = switch layer {
            case 0: m >= 4
            case 1: m >= 2.5 && m < 4
            default: m < 2.5
            }
            guard inLayer else { continue }
            let x = left + (CGFloat(stars[n]) + 1.8) * unit
            let y = top + (CGFloat(stars[n + 1]) + 1.8) * unit
            let r = max(0.5, (5.4 - m) * 0.32)
            let a = 0.12 + 0.46 * min(max((5.2 - m) / 4, 0), 1)
            context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(ink.opacity(a)))
        }
    }
}

/// How far the phone is tilted from the way it is being held, -1...1 on each axis. No compass, so
/// no jumps near metal; re-centres over a few seconds so a reader lying down is not stuck with a
/// shifted sky; smoothed so the sky glides rather than trembles.
@Observable
final class TiltSensor {
    private(set) var x: CGFloat = 0
    private(set) var y: CGFloat = 0

    @ObservationIgnored private let manager = CMMotionManager()
    @ObservationIgnored private var basePitch = Double.nan
    @ObservationIgnored private var baseRoll = Double.nan

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 60
        manager.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: .main) { [weak self] motion, _ in
            guard let self, let attitude = motion?.attitude else { return }
            let pitch = attitude.pitch
            let roll = attitude.roll
            if basePitch.isNaN { basePitch = pitch; baseRoll = roll }
            // Drift the rest position toward how the phone is held (about four seconds).
            basePitch += (pitch - basePitch) * 0.006
            baseRoll += (roll - baseRoll) * 0.006
            let tx = min(max((roll - baseRoll) / 0.35, -1), 1)
            let ty = min(max((pitch - basePitch) / 0.35, -1), 1)
            x += (CGFloat(-tx) - x) * 0.18
            y += (CGFloat(ty) - y) * 0.18
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
    }
}
