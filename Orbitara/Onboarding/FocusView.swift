import SwiftUI

/// What's on the reader's mind (Android: ui/onboarding/CosmicFocusScreen.kt). Pick any; the line
/// under the question says where the readings will start.
struct FocusView: View {
    @Binding var profile: UserProfile
    let onNext: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picked: Set<String>
    @State private var shown = false

    static let options = [
        "Love & that one person",
        "Money, wealth & security",
        "Figuring out my life path",
        "Calming my overactive mind",
        "Work, ambition & next steps",
    ]

    init(profile: Binding<UserProfile>, onNext: @escaping () -> Void) {
        _profile = profile
        self.onNext = onNext
        // Matched against the known options rather than split on commas: two contain commas.
        let saved = profile.wrappedValue.coreFocus
        _picked = State(initialValue: Set(Self.options.filter { saved.contains($0) }))
    }

    var body: some View {
        OnboardingQuestion(headline: "What's on your mind lately?") {
            VStack(spacing: 28) {
                Text(previewLine)
                    .textStyle(.todayBody.size(15, lineHeight: 21))
                    .foregroundStyle(picked.isEmpty ? Color.inkSecondary : Color.gold)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
                    .id(previewLine)
                    .transition(.opacity.combined(with: .offset(y: 6)))
                    .padding(.top, -26)
                VStack(spacing: 10) {
                    ForEach(Array(Self.options.enumerated()), id: \.offset) { index, option in
                        FocusChoice(text: option, selected: picked.contains(option)) {
                            withAnimation(.easeOut(duration: 0.2)) {
                                if picked.contains(option) { picked.remove(option) } else { picked.insert(option) }
                            }
                            store()
                        }
                        .opacity(shown ? 1 : 0)
                        .offset(y: shown ? 0 : 14)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.4).delay(Double(index) * 0.08), value: shown)
                    }
                }
            }
            .animation(.easeOut(duration: 0.26), value: previewLine)
        } button: {
            ContinueButton(enabled: !picked.isEmpty) {
                store()
                onNext()
            }
        }
        .onAppear { shown = true }
    }

    private func store() {
        profile.coreFocus = Self.options.filter { picked.contains($0) }.joined(separator: ", ")
    }

    private var previewLine: String {
        let names = Self.options.filter { picked.contains($0) }.map(Self.shortName)
        switch names.count {
        case 0: return "Pick as many as you like. Your readings will start there."
        case 1: return "Got it. Your readings will start with \(names[0])."
        case 2: return "Got it. We'll start with \(names[0]) and \(names[1])."
        default: return "Got it. We'll cover \(names.dropLast().joined(separator: ", ")) and \(names.last!)."
        }
    }

    private static func shortName(_ option: String) -> String {
        switch option {
        case "Love & that one person": "love"
        case "Money, wealth & security": "money"
        case "Figuring out my life path": "your path"
        case "Calming my overactive mind": "peace of mind"
        case "Work, ambition & next steps": "work"
        default: option.lowercased()
        }
    }
}

/// One of several choices that can all be on: gold-tinted with a gold edge when picked.
private struct FocusChoice: View {
    let text: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Button(action: action) {
            HStack {
                Text(text)
                    .textStyle(.todayBody.size(16).weight(selected ? .semibold : .regular))
                    .foregroundStyle(.ink)
                Spacer()
                Image(systemName: selected ? "checkmark" : "plus")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(selected ? Color.gold : Color.inkMuted)
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: 420, minHeight: 58)
            .background(selected ? Color.gold.opacity(0.18) : Color.cardElevated, in: shape)
            .overlay(shape.strokeBorder(selected ? Color.gold : Color.separator, lineWidth: 1))
            .scaleEffect(selected ? 1.015 : 1)
            .contentShape(shape)
        }
        .buttonStyle(.orbitaraPress)
        .sensoryFeedback(.selection, trigger: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
