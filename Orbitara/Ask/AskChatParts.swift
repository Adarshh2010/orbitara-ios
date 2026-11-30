import SwiftUI

/// The pieces that make Ask read like a conversation with one astrologer: the reader's words in
/// a soft bubble on the right, the astrologer's mark and name over each reply on the left, and
/// three dots while the reply is being written. Same palette and faces as Today; no chat-app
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
                .textStyle(OrbitaraTextStyle(face: .sans, weight: .regular, size: 17, lineHeight: 25, tracking: 0))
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

/// Three gold dots rising in turn, the way a person typing looks. Still for Reduce Motion, and
/// paused when Ask is not on screen.
struct TypingDots: View {
    var paused: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: paused || reduceMotion)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { i in
                    // Each dot lifts for a third of a 1.2 s cycle, one after another.
                    let phase = (t / 1.2 + Double(i) * -0.18).truncatingRemainder(dividingBy: 1)
                    let lift = reduceMotion ? 0 : max(0, sin(max(0, phase) * .pi * 3)) * (phase < 0.34 ? 1 : 0)
                    Circle().fill(Color.gold.opacity(0.45 + 0.55 * lift))
                        .frame(width: 7, height: 7)
                        .offset(y: -3 * lift)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .background(Color.cardInset, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .accessibilityHidden(true)
    }
}
