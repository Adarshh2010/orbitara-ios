import OrbitaraCore
import SwiftUI

/// "Ask about today" on Today (Android: ui/home/today/DailyQuestionCard.kt): the day's question
/// and two more from other parts of life, the same all day, from the same hand-written bank as Ask
/// (shared Kotlin core, so the day's questions are the ones Android shows). Three chosen for the
/// reader read as picked for them; a shuffling wall of topics read as a menu anyone gets.
struct QuestionCardView: View {
    let profile: UserProfile
    var isPremium = false

    @Environment(AppRouter.self) private var router

    private var dayOfYear: Int { Calendar.current.ordinality(of: .day, in: .year, for: .now) ?? 1 }
    @Environment(\.scenePhase) private var scenePhase
    /// A new order whenever Today appears or the app comes back, so one topic never leads every time.
    @State private var shuffle = UInt64.random(in: 0 ... .max)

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

    var body: some View {
        var generator = SeededGenerator(seed: shuffle)
        let list = questions.shuffled(using: &generator)
        let featured = list.first
        let more = Array(list.dropFirst().filter { $0.category != featured?.category }
            .reduce(into: [RecommendedQuestions.QuestionCard]()) { kept, card in
                if !kept.contains(where: { $0.category == card.category }) { kept.append(card) }
            }.prefix(2))

        VStack(alignment: .leading, spacing: 0) {
            Text("Ask about today")
                .textStyle(.heroHeadline.size(30, lineHeight: 35))
                .foregroundStyle(.ink)

            if let featured {
                VStack(alignment: .leading, spacing: 10) {
                    Text("“\(featured.question)”")
                        .textStyle(.ritual.size(28, lineHeight: 36))
                        .foregroundStyle(.ink)
                    Text("on \(featured.category.displayName.lowercased())")
                        .textStyle(.ritual.size(16, lineHeight: 20))
                        .foregroundStyle(.inkMuted)
                }
                .padding(.top, 14)

                PrimaryPill("Ask this") {
                    router.send(featured.question, topic: featured.category.askTab)
                }
                .padding(.top, 18)
            }

            if !more.isEmpty {
                Hairline().padding(.top, 28)
                ForEach(Array(more.enumerated()), id: \.element.question) { i, card in
                    if i > 0 { Hairline() }
                    Button {
                        router.send(card.question, topic: card.category.askTab)
                    } label: {
                        Text(card.question)
                            .textStyle(OrbitaraTextStyle(face: .serif, weight: .medium, size: 21, lineHeight: 26, tracking: 0))
                            .foregroundStyle(.ink)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 16)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Ask: \(card.question)")
                }
            }

            Hairline().padding(.top, more.isEmpty ? 28 : 0)
            Button {
                router.ask("")
            } label: {
                HStack {
                    Text("Or ask your own")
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
}
        .onAppear { shuffle = .random(in: 0 ... .max) }
        .onChange(of: scenePhase) { if scenePhase == .active { shuffle = .random(in: 0 ... .max) } }
    }
}

/// A small deterministic generator, so the shuffled order holds still between redraws.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }
    mutating func next() -> UInt64 {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return state
