import SwiftUI

/// The birth time (Android: ui/onboarding/BirthTimeScreen.kt), on the native time wheel instead of
/// Android's drawn dial. Not knowing it is a real answer: the chart is then cast for noon.
struct BirthTimeView: View {
    @Binding var profile: UserProfile
    let onNext: () -> Void

    @State private var time: Date
    @State private var known: Bool

    init(profile: Binding<UserProfile>, onNext: @escaping () -> Void) {
        _profile = profile
        self.onNext = onNext
        let saved = profile.wrappedValue.birthTime
        let parts = saved.split(separator: ":").compactMap { Int($0) }
        let hour = parts.count == 2 ? parts[0] : 12
        let minute = parts.count == 2 ? parts[1] : 0
        _time = State(initialValue: Calendar.current.date(from: DateComponents(year: 2000, month: 1, day: 1, hour: hour, minute: minute)) ?? .now)
        // A draft that went past this step with no time stored was "I don't know".
        _known = State(initialValue: !(saved.isEmpty && !profile.wrappedValue.birthPlace.isEmpty))
    }

    var body: some View {
        OnboardingQuestion(
            eyebrow: "Time of arrival",
            headline: "When did you take your first breath?",
            sub: "Your exact birth time calculates your Rising sign and the twelve houses of your sky."
        ) {
            VStack(spacing: 16) {
                if known {
                    DatePicker("Birth time", selection: $time, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .frame(maxWidth: 420)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                }
                VStack(alignment: .leading, spacing: 8) {
                    ChoiceRow(text: "I don't know my exact birth time", selected: !known) {
                        withAnimation(.easeInOut(duration: 0.25)) { known.toggle() }
                    }
                    if !known {
                        Text("We will calibrate your chart to solar noon (12:00 PM) for precise planetary alignments.")
                            .textStyle(.bodySmall.size(13, lineHeight: 16))
                            .foregroundStyle(Color.gold.opacity(0.85))
                            .padding(.horizontal, 6)
                    }
                }
            }
        } button: {
            ContinueButton {
                profile.birthTime = known ? Self.format(time) : ""
                onNext()
            }
        }
    }

    /// 24-hour "HH:mm", as Android stores it.
    private static func format(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 12, c.minute ?? 0)
    }
}
