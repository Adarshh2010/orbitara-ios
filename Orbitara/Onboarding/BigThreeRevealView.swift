import SwiftUI

/// The reader's Big Three, one page each (Android: ui/onboarding/BigThreeRevealView.kt): who they
/// are at their core, how they feel inside, how others first see them. Swiped or stepped through.
struct BigThreeRevealView: View {
    let sun: String
    let moon: String
    let rising: String
    let exactTime: Bool
    let onComplete: () -> Void

    @State private var page = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                HStack(spacing: 8) {
                    ForEach(0 ..< 3, id: \.self) { i in
                        Capsule()
                            .fill(i == page ? Color.gold : i < page ? Color.gold.opacity(0.45) : Color.separator)
                            .frame(width: i == page ? 24 : 7, height: 5)
                            .onTapGesture { withAnimation { page = i } }
                    }
                }
                .animation(.spring(response: 0.4, dampingFraction: 0.8), value: page)
                Spacer()
                Button("Skip", action: onComplete)
                    .textStyle(.labelSmall.size(11.5))
                    .foregroundStyle(.inkMuted)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
            }
            .padding(.top, 8)

            TabView(selection: $page) {
                ForEach(0 ..< 3, id: \.self) { i in
                    pageView(i).tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .sensoryFeedback(.selection, trigger: page)

            VStack(spacing: 10) {
                ContinueButton(title: ["Next: my Moon", "Next: my Rising", "See my full chart"][page]) {
                    if page < 2 {
                        withAnimation { page += 1 }
                    } else {
                        onComplete()
                    }
                }
                if exactTime {
                    Text("Calculated for your exact birth moment")
                        .textStyle(.labelSmall.size(12))
                        .foregroundStyle(.inkSecondary)
                }
            }
            .padding(.top, 12)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    @ViewBuilder
    private func pageView(_ i: Int) -> some View {
        let sign = [sun, moon, rising][i]
        let known = Self.knownSigns.contains(sign.lowercased().trimmingCharacters(in: .whitespaces))
        let title = switch i {
        case 0: "You're a \(sun) Sun"
        case 1: known ? "You're a \(moon) Moon" : "Your Moon sign"
        default: known ? "You're a \(rising) Rising" : "Your Rising sign"
        }
        let insight = switch i {
        case 0: Self.sunInsight(sun)
        case 1: known ? Self.moonInsight(moon) : "We couldn't work this out just now. You can check it later in your Profile."
        default: known ? Self.risingInsight(rising) : "We need your birth place to work this out. You can add it later in your Profile."
        }
        VStack(spacing: 0) {
            Group {
                switch i {
                case 0: SunVisual()
                case 1: MoonVisual()
                default: RisingVisual()
                }
            }
            .frame(width: 160, height: 160)

            Text(title)
                .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 32, lineHeight: 38, tracking: 1))
                .foregroundStyle(.ink)
                .multilineTextAlignment(.center)
                .padding(.top, 26)
            Text(insight)
                .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 15.5, lineHeight: 24, tracking: 0.3))
                .foregroundStyle(.inkSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .padding(.top, 14)
            HStack(spacing: 8) {
                Text(["☉\u{FE0E}", "☽\u{FE0E}", "AC"][i])
                    .font(.system(size: 13))
                    .foregroundStyle(.gold)
                Text(["Your Sun: who you are at your core", "Your Moon: how you feel inside", "Your Rising: how others first see you"][i])
                    .textStyle(.labelSmall.size(11).weight(.regular))
                    .foregroundStyle(.ink)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color.cardElevated, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.gold.opacity(0.35), lineWidth: 0.6))
            .padding(.top, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 4)
    }

    private static let knownSigns: Set<String> = ["aries", "taurus", "gemini", "cancer", "leo", "virgo", "libra", "scorpio", "sagittarius", "capricorn", "aquarius", "pisces"]

    static func sunInsight(_ sign: String) -> String {
        switch sign.lowercased().trimmingCharacters(in: .whitespaces) {
        case "aries": "You start things and hate waiting. You decide fast, act first and work out the details on the way."
        case "taurus": "You build slowly and keep what you build. Once you've made up your mind, very little moves you."
        case "gemini": "You think out loud and get bored quickly. You learn fastest by talking, reading and asking questions."
        case "cancer": "You look after your people first. You remember how things felt long after you forget what was said."
        case "leo": "You want your work and your love to be seen. You're generous, loyal and you hate being ignored."
        case "virgo": "You notice what's wrong before anyone else does, and you'd rather fix it yourself than explain it."
        case "libra": "You keep the peace and weigh both sides, sometimes for so long that the decision gets made for you."
        case "scorpio": "You trust slowly and feel everything deeply. You'd rather know the hard truth than a kind lie."
        case "sagittarius": "You need room to move, travel and learn. You say what you think, sometimes before you think it."
        case "capricorn": "You play the long game. You take responsibility early and keep going after others give up."
        case "aquarius": "You think differently and don't like being told how to live. Friends matter to you more than rules."
        case "pisces": "You pick up what others feel without being told. You need quiet time to recover from people."
        default: "Your Sun shows what you're here to build, and where you feel most yourself."
        }
    }

    static func moonInsight(_ sign: String) -> String {
        switch sign.lowercased().trimmingCharacters(in: .whitespaces) {
        case "aries": "You feel things fast and get over them fast. You need honesty, not careful words."
        case "taurus": "You need comfort, routine and people who don't change their minds every week."
        case "gemini": "You sort out your feelings by talking them through. Silence makes you more anxious, not less."
        case "cancer": "Home and family steady you. You hold on to memories, people and old messages."
        case "leo": "You need to feel appreciated by the people you love, out loud and often."
        case "virgo": "You calm down by sorting things out. Helping someone is how you show you care."
        case "libra": "Arguments unsettle you for days. You feel best when things are fair and calm at home."
        case "scorpio": "You love with everything you have, and a betrayal stays with you for a long time."
        case "sagittarius": "You need space and a plan to look forward to. Feeling trapped is your worst mood."
        case "capricorn": "You keep your feelings to yourself and handle things alone, even when you don't have to."
        case "aquarius": "You need friends who give you room. Too much emotional pressure makes you pull back."
        case "pisces": "You're easily moved, by music, films and other people's problems. You need time alone to reset."
        default: "Your Moon shows what you need to feel safe, and how you react when you don't get it."
        }
    }

    static func risingInsight(_ sign: String) -> String {
        switch sign.lowercased().trimmingCharacters(in: .whitespaces) {
        case "aries": "People see you as direct and quick to act. You come across as confident, sometimes impatient."
        case "taurus": "People see you as calm and steady. You come across as someone who can't be rushed."
        case "gemini": "People see you as chatty and curious. You come across younger than you are."
        case "cancer": "People see you as kind and approachable. Strangers tell you things they shouldn't."
        case "leo": "People notice you when you walk in. You come across as warm and a little dramatic."
        case "virgo": "People see you as neat, careful and capable. You come across as quieter than you really are."
        case "libra": "People see you as polite and easy to like. You come across as the one who keeps things smooth."
        case "scorpio": "People find you hard to read at first. You come across as intense, even when you're relaxed."
        case "sagittarius": "People see you as friendly and up for anything. You come across as honest, sometimes too honest."
        case "capricorn": "People see you as serious and responsible, often older than you are."
        case "aquarius": "People see you as a bit different. You come across as friendly but hard to pin down."
        case "pisces": "People see you as gentle and a little dreamy. You come across as softer than you are."
        default: "Your rising sign is the first impression you give, before people really know you."
        }
    }
}

/// The Sun as engraved line work: a ring and slowly turning rays, in gold.
private struct SunVisual: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turned = false

    var body: some View {
        ZStack {
            Circle().strokeBorder(Color.gold, lineWidth: 1.4).frame(width: 64, height: 64)
            Circle().fill(Color.gold.opacity(0.12)).frame(width: 50, height: 50)
            Canvas { context, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                for i in 0 ..< 16 {
                    let a = Double(i) * .pi / 8
                    let long = i.isMultiple(of: 2)
                    var ray = Path()
                    ray.move(to: CGPoint(x: c.x + 42 * cos(a), y: c.y + 42 * sin(a)))
                    ray.addLine(to: CGPoint(x: c.x + (long ? 70 : 58) * cos(a), y: c.y + (long ? 70 : 58) * sin(a)))
                    context.stroke(ray, with: .color(Color.gold.opacity(long ? 0.9 : 0.5)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
                }
            }
            .rotationEffect(.degrees(turned ? 22.5 : 0))
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) { turned = true }
        }
        .accessibilityHidden(true)
    }
}

/// The real Moon (the photograph Android uses), turning very slowly.
private struct MoonVisual: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turned = false

    var body: some View {
        Image(.planetMoon)
            .resizable()
            .scaledToFill()
            .frame(width: 136, height: 136)
            .clipShape(Circle())
            .rotationEffect(.degrees(turned ? 8 : -8))
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 12).repeatForever(autoreverses: true)) { turned = true }
            }
            .accessibilityHidden(true)
    }
}

/// The horizon with the ascendant rising over it.
private struct RisingVisual: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var up = false

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            var horizon = Path()
            horizon.move(to: CGPoint(x: w * 0.1, y: h * 0.62))
            horizon.addLine(to: CGPoint(x: w * 0.9, y: h * 0.62))
            context.stroke(horizon, with: .color(Color.gold.opacity(0.6)), lineWidth: 1.2)
            var arc = Path()
            arc.addArc(center: CGPoint(x: w / 2, y: h * 0.62), radius: w * 0.3, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
            context.stroke(arc, with: .color(Color.gold.opacity(0.35)), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
        }
        .overlay {
            Circle()
                .fill(Color.gold)
                .frame(width: 14, height: 14)
                .offset(x: -48 * 0.6, y: up ? -38 : 0)
        }
        .onAppear {
            guard !reduceMotion else { up = true; return }
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { up = true }
        }
        .accessibilityHidden(true)
    }
}
