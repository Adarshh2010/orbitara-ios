import OrbitaraCore
import SwiftUI

/// "Ask the astrologer" on Today (Android: ui/home/today/DailyQuestionCard.kt): one featured
/// question for today, the topics, and that topic's questions, all from the same hand-written bank
/// as Ask (shared Kotlin core, so the day's questions are the ones Android shows).
struct QuestionCardView: View {
    let profile: UserProfile
    var isPremium = false

    @Environment(AppRouter.self) private var router
    @State private var shuffle = Int.random(in: 0 ..< 997)
    @State private var topicSeed = Int.random(in: 0 ..< 997)
    @State private var spins = 0
    @State private var topic: RecommendedQuestions.InsightCategory?
    @State private var expanded = false

    private var dayOfYear: Int { Calendar.current.ordinality(of: .day, in: .year, for: .now) ?? 1 }

    private var age: Int? {
        guard let year = Int(profile.birthYear) else { return nil }
        let a = Calendar.current.component(.year, from: .now) - year
        return (10 ... 110).contains(a) ? a : nil
    }

    private var questions: [RecommendedQuestions.QuestionCard] {
        RecommendedQuestions.shared.forToday(
            dayOfYear: Int32(dayOfYear),
            isPremium: isPremium,
            recentCategories: [],
            count: 8,
            gender: profile.gender,
            goal: profile.coreFocus,
            age: age.map { KotlinInt(int: Int32($0)) }
        )
    }

    private var currentTopic: RecommendedQuestions.InsightCategory {
        topic ?? RecommendedQuestions.shared.categoryForGoal(goal: profile.coreFocus)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Ask the astrologer")
                    .textStyle(.heroHeadline.size(30, lineHeight: 35))
                    .foregroundStyle(.ink)
                Spacer()
                Button {
                    shuffle = (shuffle + 1 + Int.random(in: 0 ..< 5)) % 997
                    topicSeed = (topicSeed + 1 + Int.random(in: 0 ..< 5)) % 997
                    withAnimation(.spring(response: 0.6, dampingFraction: 1)) { spins += 1 }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.inkMuted)
                        .rotationEffect(.degrees(Double(spins) * 360))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Shuffle questions")
                .sensoryFeedback(.impact(weight: .light), trigger: spins)
            }

            let list = questions
            if !list.isEmpty {
                let featured = list[shuffle % list.count]
                VStack(alignment: .leading, spacing: 10) {
                    Text("“\(featured.question)”")
                        .textStyle(.ritual.size(28, lineHeight: 36))
                        .foregroundStyle(.ink)
                    Text("on \(featured.category.displayName.lowercased())")
                        .textStyle(.ritual.size(16, lineHeight: 20))
                        .foregroundStyle(.inkMuted)
                }
                .id(featured.question)
                .transition(.opacity.combined(with: .offset(y: 8)))
                .animation(.easeOut(duration: 0.35), value: featured.question)
                .padding(.top, 14)

                PrimaryPill("Ask this") {
                    router.send(featured.question, topic: featured.category.askTab)
                }
                .padding(.top, 18)
            }

            topics
                .padding(.top, 34)
            Hairline().padding(.top, 6)
            topicQuestions

            Hairline().padding(.top, 10)
            Button {
                router.ask("")
            } label: {
                HStack {
                    Text("Or ask about anything on your mind")
                        .textStyle(.ritual.size(19, lineHeight: 24))
                    Spacer()
                    Image(systemName: "arrow.right")
                        .font(.system(size: 15, weight: .medium))
                }
                .foregroundStyle(.gold)
                .padding(.top, 16)
                .padding(.bottom, 2)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var topics: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .bottom, spacing: 22) {
                ForEach(RecommendedQuestions.InsightCategory.entries, id: \.self) { category in
                    let locked = category.isPremiumOnly && !isPremium
                    let selected = category == currentTopic
                    Button {
                        guard !locked else { return }
                        withAnimation(.easeOut(duration: 0.25)) {
                            topic = category
                            topicSeed = Int.random(in: 0 ..< 997)
                            expanded = false
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 5) {
                                Text(category.displayName)
                                    .textStyle(OrbitaraTextStyle(face: .serif, weight: .medium, size: 22, lineHeight: 26, tracking: 0))
                                    .foregroundStyle(selected ? Color.ink : Color.inkMuted)
                                if locked {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.inkMuted)
                                        .accessibilityLabel("Pro")
                                }
                            }
                            Rectangle()
                                .fill(Color.gold)
                                .frame(height: 1.5)
                                .scaleEffect(x: selected ? 1 : 0, anchor: .leading)
                        }
                        .padding(.vertical, 6)
                        .fixedSize()
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .sensoryFeedback(.selection, trigger: selected)
                }
            }
            .padding(.horizontal, 24)
        }
        .padding(.horizontal, -24)
    }

    private var topicQuestions: some View {
        let category = currentTopic
        let list = Array(RecommendedQuestions.shared.questionsForCategory(category: category, dayOfYear: Int32(dayOfYear + topicSeed * 53), gender: profile.gender).prefix(10))
        let shown = expanded ? list : Array(list.prefix(5))
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.element) { i, question in
                if i > 0 { Hairline() }
                Button {
                    router.send(question, topic: category.askTab)
                } label: {
                    Text(question)
                        .textStyle(OrbitaraTextStyle(face: .serif, weight: .medium, size: 21, lineHeight: 26, tracking: 0))
                        .foregroundStyle(.ink)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ask: \(question)")
            }
            if list.count > 5 {
                Hairline()
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) { expanded.toggle() }
                } label: {
                    HStack {
                        Text(expanded ? "Show fewer" : "\(list.count - 5) more about \(category.displayName.lowercased())")
                            .textStyle(.todayCaption.size(14).weight(.medium))
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.system(size: 13, weight: .semibold))
                            .rotationEffect(.degrees(expanded ? 180 : 0))
                    }
                    .foregroundStyle(.inkSecondary)
                    .padding(.vertical, 14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .id("\(category.name)-\(topicSeed)")
        .transition(.opacity)
    }
}
