import OrbitaraCore
import SwiftUI

// Onboarding's building blocks (Android: ui/onboarding/OnboardingKit.kt): one question per screen,
// a large serif question, at most one short line under it, the answer, and one button.

/// The page layout for one question.
struct OnboardingQuestion<Content: View, Button: View>: View {
    var eyebrow: String?
    let headline: String
    var sub: String?
    @ViewBuilder var content: Content
    @ViewBuilder var button: Button

    var body: some View {
        VStack(spacing: 0) {
            // The question scrolls when a step holds more than the screen does, so nothing is ever
            // squeezed or cut; the one button stays where the thumb expects it.
            ScrollView {
                VStack(spacing: 0) {
                    if let eyebrow {
                        Eyebrow(eyebrow)
                            .padding(.top, 66)
                    }
                    Text(headline)
                        .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 38, lineHeight: 43, tracking: -0.4))
                        .foregroundStyle(.ink)
                        .accessibilityAddTraits(.isHeader)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, eyebrow == nil ? 84 : 10)
                    if let sub {
                        Text(sub)
                            .textStyle(.todayBody.size(15, lineHeight: 22))
                            .foregroundStyle(.inkSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 14)
                    }
                    content
                        .padding(.top, 40)
                        .padding(.bottom, 24)
                }
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            button
                .padding(.top, 8)
                .padding(.bottom, 18)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
    }
}

/// A big, quiet text field: the answer typed straight onto the page, underlined by a hairline.
struct OnboardingField: View {
    @Binding var text: String
    let placeholder: String
    var onSubmit: () -> Void = {}

    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(.inkMuted))
                .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 30, lineHeight: 36, tracking: 0))
                .foregroundStyle(.ink)
                .tint(.gold)
                .multilineTextAlignment(.center)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .textContentType(.givenName)
                .submitLabel(.continue)
                .focused($focused)
                .onSubmit(onSubmit)
                .accessibilityLabel(placeholder)
                .padding(.vertical, 10)
            Rectangle()
                .fill(.hairline)
                .frame(height: 1)
        }
        .frame(maxWidth: 420)
        .onAppear { focused = true }
    }
}

/// The main button on every question (Android: CinematicContinueButton): ivory on night, ink on
/// parchment, quiet when it cannot be pressed yet.
struct ContinueButton: View {
    var title = "Continue"
    var enabled = true
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let dark = colorScheme == .dark
        Button(action: action) {
            Text(title)
                .textStyle(OrbitaraTextStyle(face: .sans, weight: .semibold, size: 16, lineHeight: 22, tracking: 0.2))
                .foregroundStyle(enabled ? Color.primaryInk : (dark ? Color(white: 0.39) : Color(white: 0.6)))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(enabled ? Color.primaryFill : (dark ? Color(red: 0.14, green: 0.14, blue: 0.18) : Color(red: 0.84, green: 0.82, blue: 0.78)), in: Capsule())
                .shadow(color: enabled ? .black.opacity(dark ? 0.45 : 0.22) : .clear, radius: dark ? 10 : 6, y: dark ? 5 : 3)
        }
        .buttonStyle(.orbitaraPress)
        .disabled(!enabled)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: enabled)
    }
}

/// The quiet action: hairline outline, no fill (Android: TodaySecondaryPill).
struct SecondaryPill: View {
    let title: String
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: action) {
            Text(title)
                .textStyle(.todayBody.size(15).weight(.medium))
                .foregroundStyle(.ink)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 48)
                .overlay(Capsule().strokeBorder(Color.hairline.opacity(colorScheme == .dark ? 0.5 : 1), lineWidth: 0.8))
                .contentShape(Capsule())
        }
        .buttonStyle(.orbitaraPress)
    }
}

/// One choice among a few, as a large rounded row; the chosen one is filled with ink.
struct ChoiceRow: View {
    let text: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        Button(action: action) {
            Text(text)
                .textStyle(.todayBody.size(17))
                .foregroundStyle(selected ? Color.primaryInk : Color.ink)
                .padding(.horizontal, 22)
                .padding(.vertical, 16)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 420, minHeight: 62, alignment: .leading)
                .background(selected ? Color.primaryFill : Color.card, in: shape)
                .overlay(shape.strokeBorder(selected ? Color.primaryFill : Color.hairline, lineWidth: 1))
                .contentShape(shape)
        }
        .buttonStyle(.orbitaraPress)
        .sensoryFeedback(.selection, trigger: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The check before moving on, as a card that rises from the foot of the page: a plain fact the
/// reader can recognise ("You're 27"), one line of why it matters, Edit and Confirm.
struct ConfirmCard: View {
    let title: String
    let message: String
    let onEdit: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 30, lineHeight: 34, tracking: 0))
                .foregroundStyle(.ink)
            Text(message)
                .textStyle(.todayBody.size(15, lineHeight: 22))
                .foregroundStyle(.inkSecondary)
                .padding(.top, 10)
            HStack(spacing: 12) {
                SecondaryPill(title: "Edit", action: onEdit)
                PrimaryPill("Confirm", action: onConfirm)
                    .frame(maxWidth: .infinity)
            }
            .padding(.top, 22)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: shape)
        .overlay(shape.strokeBorder(Color.hairline, lineWidth: 1))
        .padding(14)
    }
}

/// The Sun sign for a birthday, on the Android app's boundaries (data/ZodiacData.kt).
enum SunSign {
    static func name(profile: UserProfile) -> String {
        ChartCacheBridge.shared.current(ChartBirthInput(profile), owner: AuthService.shared.accountKey)?.sun
            ?? name(month: profile.birthMonth, day: profile.birthDay)
    }

    static func name(month: Int, day: Int) -> String {
        let index: Int = switch (month, day) {
        case (3, 21...), (4, ...19): 0
        case (4, 20...), (5, ...20): 1
        case (5, 21...), (6, ...20): 2
        case (6, 21...), (7, ...22): 3
        case (7, 23...), (8, ...22): 4
        case (8, 23...), (9, ...22): 5
        case (9, 23...), (10, ...22): 6
        case (10, 23...), (11, ...21): 7
        case (11, 22...), (12, ...21): 8
        case (12, 22...), (1, ...19): 9
        case (1, 20...), (2, ...18): 10
        default: 11
        }
        return ZodiacNames.western[index]
    }
}

/// What a birth date says before any chart is cast: age, the weekday, the Sun sign and the Moon's
/// phase that day. All of it computed, none of it guessed (Android: BirthFacts).
enum BirthFacts {
    private static let phases = [
        "a new Moon", "a waxing crescent Moon", "a first-quarter Moon", "a waxing gibbous Moon",
        "a full Moon", "a waning gibbous Moon", "a last-quarter Moon", "a waning crescent Moon",
    ]

    static func age(_ birth: DateComponents, today: Date = .now) -> Int {
        guard let date = Calendar.current.date(from: birth) else { return 0 }
        return Calendar.current.dateComponents([.year], from: date, to: today).year ?? 0
    }

    static func weekday(_ birth: DateComponents) -> String {
        guard let date = Calendar.current.date(from: birth) else { return "" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en")
        formatter.dateFormat = "EEEE"
        return formatter.string(from: date)
    }

    /// The Moon's phase at noon UTC on the birth date, from the Sun–Moon angle.
    static func moonPhase(_ birth: DateComponents) -> String? {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        var noon = birth
        noon.hour = 12
        guard let date = utc.date(from: noon) else { return nil }
        let jd = PlanetaryTransitEngine.shared.julianDay(epochMs: Int64(date.timeIntervalSince1970 * 1000))
        let elongation = LocalMoon.shared.elongationDeg(jd: jd)
        return phases[Int((elongation + 22.5) / 45) % 8]
    }

    /// "Born on a Friday, with the Sun in Capricorn under a waxing crescent Moon."
    static func line(_ birth: DateComponents) -> String {
        let sun = SunSign.name(month: birth.month ?? 1, day: birth.day ?? 1)
        let moon = moonPhase(birth).map { " under \($0)" } ?? ""
        return "Born on a \(weekday(birth)), with the Sun in \(sun)\(moon)."
    }
}
