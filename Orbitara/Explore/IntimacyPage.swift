import OrbitaraCore
import SwiftUI

extension UserProfile {
    /// Intimacy is offered from 18. An unknown age is treated as under 18 (Android: AskQuestionBank.isAdult).
    var isAdult: Bool {
        let today = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: .now)
        guard let year = today.year, let month = today.month, let day = today.day,
              let birthMonth = Int32(exactly: birthMonth), let birthDay = Int32(exactly: birthDay) else { return false }
        let age = MomentEngine.shared.ageOn(year: Int32(year), month: Int32(month), day: Int32(day),
            birthYear: Int32(birthYear).map { KotlinInt(int: $0) }, birthMonth: birthMonth, birthDay: birthDay)
        return AskQuestionBank.shared.isAdult(age: age)
    }
}

/// The Intimacy page (Pro, adults; Android: ui/explore/IntimacyQuestions.kt): the things people
/// feel unsure about up close. Five at a time, a different five on every visit, set like the
/// questions on Today; "All questions" opens the rest in place. Each one goes to Ask under the
/// Intimacy category.
struct IntimacyPage: View {
    let onAsk: (String) -> Void
    @State private var order: [String] = AskQuestionBank.shared.intimacyShuffled(count: Int32.max)
    @State private var showsAll = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("The things you wonder about and never ask.")
                    .textStyle(.ritual).foregroundStyle(.inkSecondary)
                    .padding(.bottom, 22)
                Hairline()
                ForEach(showsAll ? order : Array(order.prefix(5)), id: \.self) { question in
                    Button { onAsk(question) } label: {
                        Text(question).textStyle(.editorialTitle).foregroundStyle(.ink)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            .padding(.vertical, 8).contentShape(Rectangle())
                    }
                    .buttonStyle(.orbitaraRowPress)
                    .accessibilityLabel("Ask: \(question)")
                    Hairline()
                }
                if !showsAll {
                    Button("All questions") { withAnimation { showsAll = true } }
                        .textStyle(.todayCaption.size(15).weight(.medium)).tint(.gold)
                        .frame(minHeight: 48)
                }
            }
            .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 40)
            .frame(maxWidth: 680, alignment: .leading).frame(maxWidth: .infinity)
        }
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle("Intimacy")
        .navigationBarTitleDisplayMode(.large)
    }
}
