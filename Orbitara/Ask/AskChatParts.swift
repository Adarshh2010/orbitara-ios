import SwiftUI

/// The pieces that make Ask read like a conversation with one astrologer: the reader's words in
/// a soft bubble on the right, the astrologer's mark and name over each reply on the left, and
/// a turning Moon or planet while the reply is being written. Same palette and faces as Today; no chat-app
/// chrome (no tails, no timestamps, no read receipts).

/// The astrologer's mark: Ask's orbit glyph in a thin gold ring.
struct AstrologerMark: View {
    var size: CGFloat = 30
    var body: some View {
        ZStack {
            Circle().fill(Color.cardInset)
            Circle().strokeBorder(Color.gold.opacity(0.55), lineWidth: 1)
            Image(systemName: "circle.circle").font(.system(size: size * 0.46)).foregroundStyle(.gold)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The name line over each reply: the mark, then "Your astrologer".
struct AstrologerHeader: View {
    var confirmedDeep = false

    var body: some View {
        HStack(spacing: 10) {
            AstrologerMark()
            VStack(alignment: .leading, spacing: 3) {
                Text("Your astrologer").textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                if confirmedDeep {
                    Text("Deep Reading").textStyle(.todayCaption).foregroundStyle(.gold)
                }
            }
        }
    }
}

/// What the reader asked, in their own words, on the right. Wide enough for two lines of a
/// long question, never the full width, so the page reads as two voices.
struct UserBubble: View {
    let text: String
    var body: some View {
        HStack {
            Spacer(minLength: 56)
            Text(text.trimmingCharacters(in: .whitespacesAndNewlines))
                .textStyle(OrbitaraTextStyle(face: .sans, weight: .regular, size: 16, lineHeight: 25, tracking: 0))
                .foregroundStyle(.ink)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(Color.cardInset, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.hairline, lineWidth: 0.5))
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("You asked: \(text)")
    }
}

/// The small body beside the waiting line: the planet the line is about, one fading into the next;
/// anything else is the Moon (Android: TypingBody, bodyForStep).
struct TypingBody: View {
    let step: String
    var paused = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func body(for step: String) -> String {
        let s = step.lowercased()
        let words = Set(s.split { !$0.isLetter }.map(String.init))
        if let named = ["venus", "saturn", "jupiter", "mercury", "mars", "sun", "moon"].first(where: words.contains) { return named }
        if s.contains("7th") || s.contains("5th house of romance") { return "venus" }
        if s.contains("10th") || s.contains("6th") { return "saturn" }
        if s.contains("2nd") || s.contains("11th") || s.contains("9th") { return "jupiter" }
        if s.contains("learning") || s.contains("3rd") { return "mercury" }
        return "moon"
    }

    var body: some View {
        let id = Self.body(for: step)
        ZStack {
            if id == "moon" { TurningMoon(size: 36, paused: paused).transition(.opacity) }
            else { PlanetGlobe(id: id, size: id == "saturn" ? 54 : 38, turnSeconds: 16).id(id).transition(.opacity) }
        }
        .frame(width: 44, height: 44)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: id)
        .accessibilityHidden(true)
    }
}

/// The lines under "The astrology behind this": a line about a planet carries the planet.
struct AskBasisRows: View {
    let basis: AskAnswer.Basis

    private static func named(in title: String) -> String? {
        let known = ["sun", "moon", "mercury", "venus", "mars", "jupiter", "saturn", "uranus", "neptune"]
        return title.lowercased().split { !$0.isLetter }.map(String.init).first(where: known.contains)
    }

    var body: some View {
        let evidence = basis.evidence ?? []
        let bodies = evidence.map { Self.named(in: $0.title) }
        let indented = bodies.contains { $0 != nil }
        VStack(alignment: .leading, spacing: 12) {
            if let label = basis.label { Text(label).textStyle(.todayCaption).foregroundStyle(.inkSecondary) }
            ForEach(Array(evidence.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .top, spacing: 0) {
                    if indented {
                        ZStack {
                            // A birth chart's Moon is not tonight's, so it is shown whole.
                            if let id = bodies[index] { SkyThumb(id: id, size: 34, moonAngle: 180, still: true) }
                        }
                        .frame(width: 52, height: 36, alignment: .leading)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title).textStyle(.ritual.size(18, lineHeight: 24)).foregroundStyle(.ink)
                        Text(item.detail).textStyle(.todayCaption.size(15)).foregroundStyle(.inkSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
            }
            if let limitation = basis.limitation, !limitation.isEmpty {
                Text(limitation).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            }
        }
    }
}
