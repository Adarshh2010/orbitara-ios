import SwiftUI

/// Slide to begin (Android: SwipeToUnlockSlider in ui/components/SwipeSlider.kt).
///
/// A white puck on a soft track. Past three quarters it completes: the puck snaps home, turns to a
/// tick, a success haptic plays, and after a beat the action runs. Short of that it springs back.
struct SwipeToUnlockSlider: View {
    let text: String
    let onUnlock: () -> Void
    var trackHeight: CGFloat = 60

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var offset: CGFloat = 0
    @State private var completed = false
    @State private var trackWidth: CGFloat = 0
    @State private var successTick = 0

    private var dark: Bool { colorScheme == .dark }
    private var inset: CGFloat { 4 }
    private var thumb: CGFloat { trackHeight - inset * 2 }
    private var maxDrag: CGFloat { max(trackWidth - thumb - inset * 2, 0) }
    private var progress: CGFloat { maxDrag > 0 ? min(max(offset / maxDrag, 0), 1) : 0 }
    private var nearEnd: Bool { progress >= 0.8 || completed }

    var body: some View {
        ZStack(alignment: .leading) {
            // Gold fill behind the puck.
            if offset > 0 {
                Capsule()
                    .fill(Color.gold.opacity(dark ? 0.18 : 0.14))
                    .frame(width: offset + thumb / 2 + inset)
            }

            // The destination: a ring with a tick.
            HStack {
                Spacer()
                ZStack {
                    Circle().fill(dark ? Color.white.opacity(0.08 + progress * 0.10) : Color.black.opacity(0.05 + progress * 0.08))
                    Circle().strokeBorder(Color.gold.opacity((dark ? 0.25 : 0.35) + progress * 0.45), lineWidth: 1)
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color.gold.opacity((dark ? 0.50 : 0.65) + progress * (dark ? 0.50 : 0.35)))
                }
                .frame(width: thumb - 14, height: thumb - 14)
                .padding(.trailing, inset + 8)
            }

            Text(text)
                .textStyle(OrbitaraTextStyle(face: .sans, weight: .medium, size: 14.5, lineHeight: 20, tracking: 0.3))
                .foregroundStyle(dark ? Color.white.opacity(0.85) : Color.ink.opacity(0.9))
                .opacity(min(max(1 - progress * 2.2, 0), 1))
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .padding(.leading, thumb + inset + 8)
                .padding(.trailing, thumb + 6)

            // The puck.
            ZStack {
                Circle()
                    .fill(dark ? Color.white : Color(red: 0.988, green: 0.984, blue: 0.973))
                    .shadow(color: .black.opacity(0.22), radius: 5, y: 3)
                Circle()
                    .strokeBorder(nearEnd ? Color.gold.opacity(0.9) : Color.black.opacity(dark ? 0.12 : 0.09), lineWidth: nearEnd ? 1.5 : 0.5)
                Image(systemName: nearEnd ? "checkmark" : "chevron.right")
                    .font(.system(size: nearEnd ? 20 : 17, weight: .medium))
                    .foregroundStyle(Color(red: 0.08, green: 0.06, blue: 0.12))
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
            }
            .frame(width: thumb, height: thumb)
            .padding(.leading, inset)
            .offset(x: offset)
            .gesture(drag)
        }
        .frame(height: trackHeight)
        .frame(maxWidth: .infinity)
        .background(dark ? Color(red: 0x28 / 255, green: 0x20 / 255, blue: 0x3E / 255).opacity(0x35 / 255) : Color(red: 0xED / 255, green: 0xE6 / 255, blue: 0xDA / 255).opacity(0.9), in: Capsule())
        .overlay(Capsule().strokeBorder(dark ? Color.white.opacity(0.16) : Color.black.opacity(0.10), lineWidth: 0.5))
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width in
            trackWidth = width
            let travel = max(width - thumb - inset * 2, 0)
            offset = completed ? travel : min(offset, travel)
        }
        .sensoryFeedback(.success, trigger: successTick)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: nearEnd)
        .accessibilityElement()
        .accessibilityLabel(text)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { complete() }
        .task(id: completed) {
            guard completed else { return }
            if !reduceMotion {
                do { try await Task.sleep(for: .milliseconds(420)) }
                catch { return }
            }
            guard !Task.isCancelled else { return }
            onUnlock()
        }
        .onDisappear { completed = false; offset = 0 }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard !completed, maxDrag > 0 else { return }
                offset = min(max(value.translation.width, 0), maxDrag)
            }
            .onEnded { _ in
                guard !completed, maxDrag > 0 else { return }
                if offset >= maxDrag * 0.75 {
                    complete()
                } else {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 1)) { offset = 0 }
                }
            }
    }

    private func complete() {
        guard !completed else { return }
        completed = true
        withAnimation(reduceMotion ? nil : .timingCurve(0.4, 0, 0.2, 1, duration: 0.16)) { offset = maxDrag }
        successTick += 1
    }
}
