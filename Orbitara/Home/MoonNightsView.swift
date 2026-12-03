import OrbitaraCore
import SwiftUI

extension TodayMoonPlan {
    @MainActor func sky(at instant: Date) -> LocalMoonSky {
        Sky.shared.moon(latitude: horizon?.latitude ?? 0, longitude: horizon?.longitude ?? 0, zoneId: zone.identifier,
            epochMs: Int64(instant.timeIntervalSince1970 * 1000), placeLabel: horizon?.label ?? "")
    }
}

/// A week back and a whole cycle ahead, every night at the same 9 PM as the Moon on Today.
struct MoonNights: Identifiable {
    struct Night {
        let offset: Int
        let date: Date
        let sky: LocalMoonSky
        /// Degrees past new, only ever growing, so the light can be read between two nights.
        let angle: Double
    }

    static let back = 7, ahead = 29
    let id = UUID()
    let zone: TimeZone
    let nights: [Night]

    @MainActor init(plan: TodayMoonPlan, tonight: LocalMoonSky?) {
        zone = plan.zone
        var list: [Night] = []
        for offset in -Self.back ... Self.ahead {
            // A night the local clock skips takes the same instant a day on from the last one.
            guard let evening = plan.evening(nightsAgo: -offset) ?? list.last?.date.addingTimeInterval(86_400) else { continue }
            let sky = (offset == 0 ? tonight : nil) ?? plan.sky(at: evening)
            var angle = sky.elongationDeg
            while let last = list.last, angle < last.angle { angle += 360 }
            list.append(Night(offset: offset, date: evening, sky: sky, angle: angle))
        }
        nights = list
    }
}

/// The Moon, night by night: one large Moon on a dark page that fills and empties under the
/// reader's thumb (Android: MoonNightsPage.kt). Always the night palette. Nothing bounces: a fling
/// comes to rest exactly on a night, and words change inside a space of fixed height.
struct MoonNightsView: View {
    let nights: MoonNights
    let onAsk: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var day = Double(-MoonNights.back)
    @State private var dragFrom: Double?
    @State private var touched = false
    @State private var appeared = false

    private static let perDay: CGFloat = 44
    private var low: Double { Double(nights.nights.first?.offset ?? 0) }
    private var high: Double { Double(nights.nights.last?.offset ?? 0) }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                MoonNightsFace(nights: nights, day: day, page: geo.size, appeared: appeared, ticks: touched,
                               onAsk: { question in dismiss(); onAsk(question) }, onTonight: { touched = false; move(to: 0, seconds: 1.1) },
                               onStep: { step in touched = true; day = min(max((day + step).rounded(), low), high) })
                    .frame(minHeight: geo.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
        .background(Color.black.ignoresSafeArea())
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance: 8)
            .onChanged { value in
                if dragFrom == nil {
                    guard abs(value.translation.width) > abs(value.translation.height) else { return }
                    dragFrom = day + value.translation.width / Self.perDay
                }
                guard let dragFrom else { return }
                touched = true
                day = min(max(dragFrom - value.translation.width / Self.perDay, low), high)
            }
            .onEnded { value in
                guard let from = dragFrom else { return }
                dragFrom = nil
                let target = min(max((from - value.predictedEndTranslation.width / Self.perDay).rounded(), low), high)
                withAnimation(reduceMotion ? nil : .spring(response: 0.66, dampingFraction: 1)) { day = target }
            })
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
        .onAppear {
            if reduceMotion { day = 0; appeared = true } else {
                withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.9)) { appeared = true }
                withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 2.2).delay(0.12)) { day = 0 }
            }
        }
        .onChange(of: ProfileStore.shared.lease) { dismiss() }
    }

    private func move(to target: Double, seconds: Double) {
        withAnimation(reduceMotion ? nil : .timingCurve(0.16, 1, 0.3, 1, duration: seconds)) { day = target }
    }
}

private struct MoonNightsFace: View, Animatable {
    let nights: MoonNights
    var day: Double
    let page: CGSize
    let appeared: Bool
    let ticks: Bool
    let onAsk: (String) -> Void
    let onTonight: () -> Void
    let onStep: (Double) -> Void
    @Environment(\.dismiss) private var dismiss

    var animatableData: Double { get { day } set { day = newValue } }

    private func dateText(_ night: MoonNights.Night) -> String {
        night.date.formatted(Date.FormatStyle(timeZone: nights.zone).weekday(.wide).day().month(.wide))
    }

    private func label(_ night: MoonNights.Night) -> String {
        switch night.offset {
        case 0: "Tonight"
        case -1: "Last night"
        case 1: "Tomorrow night"
        default: dateText(night)
        }
    }

    private func phase(_ sky: LocalMoonSky) -> String {
        let name = sky.phaseName.lowercased()
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    private var elongation: Double {
        let list = nights.nights
        guard let first = list.first else { return 0 }
        let at = min(max(day - Double(first.offset), 0), Double(list.count - 1))
        let i = Int(at), j = min(i + 1, list.count - 1)
        return list[i].angle + (list[j].angle - list[i].angle) * (at - Double(i))
    }

    var body: some View {
        let list = nights.nights
        let index = min(max(Int(day.rounded()) - (list.first?.offset ?? 0), 0), list.count - 1)
        let night = list[index]
        let sky = night.sky
        let moon = min(page.width * 0.84, page.height * 0.44, 420)
        VStack(spacing: 0) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 18, weight: .regular)).foregroundStyle(.ink)
                    .frame(width: 48, height: 48).contentShape(Rectangle())
            }
            .accessibilityLabel("Close")
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 8)
            MoonFilm(elongation: elongation, size: moon)
                .scaleEffect(appeared ? 1 : 0.94)
                .opacity(appeared ? 1 : 0)
                .padding(.top, max(page.height * 0.05, 8))
            VStack(spacing: 0) {
                Eyebrow(label(night))
                Text(phase(sky)).textStyle(.heroHeadline.size(40, lineHeight: 46)).foregroundStyle(.ink)
                    .contentTransition(.opacity).padding(.top, 10)
                Text("In \(sky.moonSignWestern)  ·  \(sky.illuminatedPercent)% lit")
                    .textStyle(.ritual.size(21, lineHeight: 28)).monospacedDigit().foregroundStyle(.inkSecondary)
                    .padding(.top, 8)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 124, alignment: .top)
            .padding(.horizontal, 24)
            .padding(.top, max(page.height * 0.045, 12))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("The Moon, night by night")
            .accessibilityValue("\(label(night)): \(phase(sky)), \(sky.illuminatedPercent) percent lit, in \(sky.moonSignWestern)")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: onStep(1)
                case .decrement: onStep(-1)
                @unknown default: break
                }
            }
            NightRuler(position: day, nights: list).frame(height: 52).padding(.top, 20)
            Button {
                let name = sky.phaseName.lowercased()
                onAsk(night.offset == 0
                    ? "Tonight's Moon is \(name)\(sky.moonSignWestern.isEmpty ? "" : " in \(sky.moonSignWestern)"). How does it affect me, and what should I do with it?"
                    : "On \(dateText(night)) the Moon is \(name) in \(sky.moonSignWestern). How does that night affect me?")
            } label: {
                Text("What this night means for you").textStyle(.editorialTitle.size(21, lineHeight: 27)).foregroundStyle(.gold)
                    .padding(.horizontal, 16).frame(minHeight: 48)
            }
            .buttonStyle(.orbitaraRowPress)
            .padding(.top, 20)
            // Always takes its space, so nothing moves when it fades in.
            Button(action: onTonight) {
                Text("Back to tonight").textStyle(.todayCaption.size(15)).foregroundStyle(.inkSecondary)
                    .padding(.horizontal, 16).frame(minHeight: 44)
            }
            .buttonStyle(.orbitaraRowPress)
            .opacity(night.offset == 0 ? 0 : 1)
            .animation(.easeInOut(duration: 0.22), value: night.offset == 0)
            .disabled(night.offset == 0)
            .accessibilityHidden(night.offset == 0)
            .padding(.bottom, 12)
        }
        .sensoryFeedback(trigger: night.offset) { _, _ in ticks ? .selection : nil }
    }
}

/// A ruler of nights under a fixed gold mark. New Moons are an open ring, Full Moons a filled one.
private struct NightRuler: View {
    let position: Double
    let nights: [MoonNights.Night]

    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 22, base = size.height - 8, mid = size.width / 2
            for (index, night) in nights.enumerated() {
                let x = mid + (Double(night.offset) - position) * step
                guard x > -step, x < size.width + step else { continue }
                // Ticks fade toward the edges of the page.
                let fade = min(max(1 - abs(x - mid) / mid, 0), 1)
                var tick = Path()
                tick.move(to: CGPoint(x: x, y: base))
                tick.addLine(to: CGPoint(x: x, y: base - (night.offset == 0 ? 16 : 9)))
                context.stroke(tick, with: .color(Color.ink.opacity(0.55 * fade)), style: StrokeStyle(lineWidth: 1, lineCap: .round))
                let name = night.sky.phaseName
                if index == 0 || nights[index - 1].sky.phaseName != name, name == "New Moon" || name == "Full Moon" {
                    let dot = Path(ellipseIn: CGRect(x: x - 3.5, y: base - 29.5, width: 7, height: 7))
                    if name == "Full Moon" { context.fill(dot, with: .color(Color.ink.opacity(fade))) }
                    else { context.stroke(dot, with: .color(Color.ink.opacity(fade)), lineWidth: 1) }
                }
            }
            var mark = Path()
            mark.move(to: CGPoint(x: mid, y: base + 4))
            mark.addLine(to: CGPoint(x: mid, y: base - 18))
            context.stroke(mark, with: .color(.gold), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        }
        .accessibilityHidden(true)
    }
}
