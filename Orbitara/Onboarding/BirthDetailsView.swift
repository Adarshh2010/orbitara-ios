import SwiftUI

/// Who the reader is, one question at a time: first name, birthday, then which describes them
/// (Android: ui/onboarding/BirthDetailsScreen.kt).
///
/// The birthday is read back before it is accepted ("You're 27. Born on a Friday, with the Sun in
/// Capricorn under a waxing crescent Moon."): every reading is built on this date, and seeing it as
/// a person rather than as digits is when a wrong year gets noticed. On iPhone it is picked on the
/// native date wheel instead of Android's three dropdowns.
struct BirthDetailsView: View {
    @Binding var profile: UserProfile
    @Binding var stage: Int
    let onNext: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var birthday: Date
    @State private var birthdayChosen: Bool
    @State private var confirming = false

    /// A resumed draft brings its birthday back; a first run starts the wheel at 1 January 2000
    /// and waits for the reader to move it.
    init(profile: Binding<UserProfile>, stage: Binding<Int>, onNext: @escaping () -> Void) {
        _profile = profile
        _stage = stage
        self.onNext = onNext
        let p = profile.wrappedValue
        if let year = Int(p.birthYear), p.birthMonth > 0, p.birthDay > 0,
           let date = Calendar.current.date(from: DateComponents(year: year, month: p.birthMonth, day: p.birthDay)) {
            _birthday = State(initialValue: date)
            _birthdayChosen = State(initialValue: true)
        } else {
            _birthday = State(initialValue: Calendar.current.date(from: DateComponents(year: 2000, month: 1, day: 1)) ?? .now)
            _birthdayChosen = State(initialValue: false)
        }
    }

    /// Stored value to label. Values stay "Female"/"Male" so existing profiles keep working.
    private static let genders = [("Female", "Woman"), ("Male", "Man"), ("Non-binary", "Non-binary")]

    /// From 1 January 1930 to the last day of the year a 13-year-old was born in.
    private static let birthdayRange: ClosedRange<Date> = {
        let calendar = Calendar.current
        let lastYear = calendar.component(.year, from: .now) - 13
        let start = calendar.date(from: DateComponents(year: 1930, month: 1, day: 1))!
        let end = calendar.date(from: DateComponents(year: lastYear, month: 12, day: 31))!
        return start ... end
    }()

    var body: some View {
        ZStack {
            switch stage {
            case 0: nameQuestion
            case 1: birthdayQuestion
            default: genderQuestion
            }
        }
        .animation(OrbitaraMotion.animation(.standard, reduced: reduceMotion), value: stage)
    }

    private var nameQuestion: some View {
        OnboardingQuestion(headline: "What's your first name?", sub: "It's how your readings will greet you.") {
            OnboardingField(
                text: Binding(get: { profile.name }, set: { profile.name = String($0.prefix(40)) }),
                placeholder: "First name",
                onSubmit: { if !profile.name.trimmingCharacters(in: .whitespaces).isEmpty { stage = 1 } }
            )
        } button: {
            ContinueButton(enabled: !profile.name.trimmingCharacters(in: .whitespaces).isEmpty) { stage = 1 }
        }
        .transition(.opacity)
    }

    private var birthdayQuestion: some View {
        ZStack(alignment: .bottom) {
            OnboardingQuestion(headline: "When's your birthday?", sub: "Your Sun and Moon are worked out from it.") {
                DatePicker("Birthday", selection: $birthday, in: Self.birthdayRange, displayedComponents: .date)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .tint(.gold)
                    .frame(maxWidth: 420)
                    .onChange(of: birthday) { _, date in
                        birthdayChosen = true
                        store(date)
                    }
            } button: {
                ContinueButton(enabled: birthdayChosen) { confirming = true }
            }

            if confirming {
                let parts = components
                ConfirmCard(
                    title: "You're \(BirthFacts.age(parts))",
                    message: "\(BirthFacts.line(parts)) Make sure it's right: your whole chart is built on this date.",
                    onEdit: { confirming = false },
                    onConfirm: {
                        confirming = false
                        stage = 2
                    }
                )
                .transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(OrbitaraMotion.animation(.standard, reduced: reduceMotion), value: confirming)
        .transition(.opacity)
    }

    private var genderQuestion: some View {
        OnboardingQuestion(headline: "Which describes you?", sub: "So your readings speak to you, not to everyone.") {
            VStack(spacing: 12) {
                ForEach(Self.genders, id: \.0) { value, label in
                    ChoiceRow(text: label, selected: profile.gender.caseInsensitiveCompare(value) == .orderedSame) {
                        profile.gender = value
                    }
                }
            }
        } button: {
            ContinueButton(enabled: Self.genders.contains { $0.0 == profile.gender } && birthdayChosen) {
                profile.name = normalizeDisplayName(profile.name)
                onNext()
            }
        }
        .transition(.opacity)
    }

    private var components: DateComponents {
        DateComponents(year: Int(profile.birthYear), month: profile.birthMonth, day: profile.birthDay)
    }

    private func store(_ date: Date) {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        profile.birthDay = parts.day ?? 0
        profile.birthMonth = parts.month ?? 0
        profile.birthYear = parts.year.map(String.init) ?? ""
    }
}
