import SwiftUI

/// "Where is your life right now?" (Android: ui/onboarding/SelfRatingScreen.kt), asked after the
/// offer. Each rung is recognised in plain words, never flattered and never consoled, and none of
/// it mentions a planet: the chart is not what is being described here.
struct LifeRatingView: View {
    @Binding var profile: UserProfile
    let onNext: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var score: Int

    init(profile: Binding<UserProfile>, onNext: @escaping () -> Void) {
        _profile = profile
        self.onNext = onNext
        let saved = profile.wrappedValue.lifeScore
        _score = State(initialValue: (0 ... 10).contains(saved) ? saved : 7)
    }

    private struct Level {
        let title: String
        let recognition: String
        let next: String
    }

    private static let levels: [Level] = [
        Level(title: "At zero", recognition: "You didn't pick this number carelessly. There is nothing held in reserve right now, and keeping an ordinary face on in front of other people is costing more than whatever started this.", next: "Nothing here will ask you to perform. Your chart gets read exactly as it is."),
        Level(title: "Carrying it alone", recognition: "You are the person others come to, and your own list of people to go to is short or empty. You stopped bringing it up a while ago, because the answer never changed and explaining it cost more than carrying it.", next: "Your chart shows where that weight actually sits. That is a more useful place to begin than advice."),
        Level(title: "Running on reserves", recognition: "You still function. Work gets done, messages get answered, and it takes nearly everything you have to look unremarkable while doing it. This tiredness isn't from one bad week. It has been accumulating.", next: "We look for what has been draining, rather than for what is wrong with you."),
        Level(title: "Waiting for it to lift", recognition: "Some part of you knows this isn't permanent. The problem is that nobody has given you a date, and waiting without one is its own kind of work.", next: "Timing is the part of a chart worth having. That is what step two is for."),
        Level(title: "Outgrown the life", recognition: "The life you're living fits a person you have already stopped being. Nothing is wrong enough to walk away from and nothing is right enough to stay for, which is why it's so hard to explain to anyone.", next: "That gap usually shows up in a chart as a specific placement rather than a mood. We'll find it."),
        Level(title: "Half moved", recognition: "You can't return to who you were two years ago, and the newer version isn't load-bearing yet. Standing between the two is the least comfortable place on this scale, and most people pass through it rather than live here.", next: "The midpoint is where a chart earns its keep. It tells you which direction is actually yours."),
        Level(title: "Starting to trust yourself", recognition: "Your own judgment has been right more often lately than you give it credit for. You still run it past someone else first, out of a habit formed when it wasn't.", next: "We'll show you where that instinct sits in your chart, so you stop filing it under luck."),
        Level(title: "A good stretch", recognition: "Things are working. You're also aware you didn't fully control why they're working, which is exactly why you'd hesitate to call this settled.", next: "Knowing what is holding it up is how you keep it. That's a chart question."),
        Level(title: "Deliberate", recognition: "You stopped waiting for permission somewhere along the way. You decide quickly now, you're right often enough, and it has stopped surprising you when you are.", next: "Your chart separates the results you built from the ones that were timing. Both are worth knowing apart."),
        Level(title: "In your stride", recognition: "You're not braced against anything at the moment. That is rarer than it sounds: and if you've been here before, you already know it behaves like a season rather than a personality.", next: "We'll mark what is carrying this, so you recognise the shift when it comes."),
        Level(title: "You chose ten", recognition: "Ten is a claim. Either this is the clearest run of your life, or you're simply not a person who hedges. Both are true of someone, and both are worth reading properly.", next: "A ten gets the same honest chart as a zero. There is no flattery built into it."),
    ]

    var body: some View {
        OnboardingQuestion(
            headline: "Where is your life right now?",
            sub: "Just between us. Your answer sets the tone of your readings."
        ) {
            VStack(spacing: 0) {
                Text("\(score)")
                    .font(Font(OrbitaraFont.uiFont(.displaySans, .bold, size: 72)))
                    .tracking(-2)
                    .foregroundStyle(score >= 8 ? Color.gold : Color.ink)
                    .contentTransition(reduceMotion ? .identity : .numericText(value: Double(score)))
                    .padding(.top, -16)
                RatingRuler(score: $score)
                    .padding(.top, 12)
                Rectangle().fill(Color.lineSeparator).frame(height: 1).padding(.top, 28)
                let level = Self.levels[score]
                let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
                VStack(alignment: .leading, spacing: 0) {
                    Text(level.title)
                        .textStyle(OrbitaraTextStyle(face: .serif, weight: .medium, size: 26, lineHeight: 31, tracking: 0))
                        .foregroundStyle(.ink)
                    Text(level.recognition)
                        .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 18, lineHeight: 27, tracking: 0))
                        .foregroundStyle(.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 10)
                    Text(level.next)
                        .textStyle(.bodySmall.size(13, lineHeight: 18))
                        .foregroundStyle(.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 14)
                }
                .padding(20)
                .frame(maxWidth: .infinity, minHeight: 175, alignment: .topLeading)
                .background(Color.cardElevated.opacity(0.9), in: shape)
                .overlay(shape.strokeBorder(Color.gold.opacity(0.24), lineWidth: 1))
                .id(score)
                .transition(reduceMotion ? .identity : .opacity.combined(with: .offset(y: 8)))
                .padding(.top, 20)
            }
            .animation(OrbitaraMotion.animation(.instant, reduced: reduceMotion), value: score)
            .frame(maxWidth: 460)
        } button: {
            ContinueButton(title: "Continue with \(score)") {
                profile.lifeScore = score
                onNext()
            }
        }
        .onChange(of: score) { _, s in profile.lifeScore = s }
    }
}

/// A ruler from 0 to 10 that the reader drags along; it settles on whole numbers with a tick of
/// haptic at each one.
private struct RatingRuler: View {
    @Binding var score: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let step = w / 10
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    for i in 0 ... 10 {
                        let x = CGFloat(i) * step
                        let major = i % 5 == 0
                        let lit = i <= score
                        var tick = Path()
                        tick.move(to: CGPoint(x: x, y: size.height / 2 - (major ? 14 : 9)))
                        tick.addLine(to: CGPoint(x: x, y: size.height / 2 + (major ? 14 : 9)))
                        context.stroke(tick, with: .color(lit ? Color.gold : Color.inkMuted.opacity(0.5)), style: StrokeStyle(lineWidth: major ? 1.6 : 1.1, lineCap: .round))
                    }
                    var rail = Path()
                    rail.move(to: CGPoint(x: 0, y: size.height / 2))
                    rail.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                    context.stroke(rail, with: .color(Color.lineSeparator), lineWidth: 1)
                }
                Circle()
                    .fill(Color.gold)
                    .frame(width: 22, height: 22)
                    .overlay(Circle().strokeBorder(Color.canvas, lineWidth: 3))
                    .position(x: CGFloat(score) * step, y: geo.size.height / 2)
                    .animation(OrbitaraMotion.animation(.instant, reduced: reduceMotion), value: score)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let s = Int((value.location.x / step).rounded())
                        score = min(max(s, 0), 10)
                    }
            )
            .sensoryFeedback(.selection, trigger: score)
        }
        .frame(height: 56)
        .overlay(alignment: .bottom) {
            HStack {
                Text("0")
                Spacer()
                Text("10")
            }
            .textStyle(.labelSmall)
            .foregroundStyle(.inkMuted)
            .offset(y: 18)
        }
        .padding(.horizontal, 11)
        .accessibilityElement()
        .accessibilityLabel("Where your life sits today, on a scale of zero to ten")
        .accessibilityValue("\(score)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: score = min(score + 1, 10)
            case .decrement: score = max(score - 1, 0)
            @unknown default: break
            }
        }
    }
}
