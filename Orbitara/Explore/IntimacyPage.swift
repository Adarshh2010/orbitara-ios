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

/// The Intimacy page (adults; anyone 18 or over can read it, asking is part of Pro; Android: ui/explore/IntimacyQuestions.kt): the things people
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
                SkyPhoto(name: "horsehead").padding(.bottom, 22)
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
        .onChange(of: AskedMemory.shared.count) { order = AskQuestionBank.shared.intimacyShuffled(count: Int32.max) }
    }
}

/// What a reader under 18 sees in place of the Intimacy page (Android: IntimacyAgeGate): the
/// shape of a page, blurred, with "18+" over it. The lines behind are placeholders, never the
/// real questions.
struct IntimacyAgeGate: View {
    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(0..<6, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 6).fill(Color.inkMuted.opacity(0.22))
                        .frame(height: 18).frame(maxWidth: index.isMultiple(of: 2) ? 280 : 210, alignment: .leading)
                        .padding(.vertical, 18)
                    Hairline()
                }
            }
            .blur(radius: 14)
            .accessibilityHidden(true)
            VStack(spacing: 10) {
                Text("18+").textStyle(.heroHeadline.size(44, lineHeight: 48)).foregroundStyle(.ink)
                Text("Intimacy opens on your 18th birthday.")
                    .textStyle(.ritual).foregroundStyle(.inkSecondary).multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 24).padding(.top, 8)
        .frame(maxWidth: 680).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle("Intimacy")
        .navigationBarTitleDisplayMode(.large)
    }
}
